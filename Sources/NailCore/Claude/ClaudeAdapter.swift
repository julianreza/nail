import Foundation

/// Menjalankan Claude Code yang terpasang dan sudah login: satu proses per giliran, di folder project.
public struct ClaudeAdapter: AgentAdapter {
    public let id = AgentID.claude
    private let directory: URL
    private let locate: @Sendable () async -> URL?
    private let rules: @Sendable () -> String?
    private let skill: @Sendable (String) -> String?
    /// Batas satu giliran ticket, tidak termasuk waktu menunggu pemilik.
    private let turnLimit: Duration
    private let turns = ClaudeTurns()

    /// `rules` adalah isi `RULES.md` project; `skill` memberi isi skill menurut id-nya.
    public init(directory: URL, locate: @escaping @Sendable () async -> URL?, rules: @escaping @Sendable () -> String? = { nil },
                skill: @escaping @Sendable (String) -> String? = { _ in nil }) {
        self.directory = directory
        self.locate = locate
        self.rules = rules
        self.skill = skill
        turnLimit = .seconds(60 * 60)
    }

    init(directory: URL, executable: URL?, turnLimit: Duration = .seconds(60 * 60)) {
        self.directory = directory
        locate = { executable }
        rules = { nil }
        skill = { _ in nil }
        self.turnLimit = turnLimit
    }

    /// App yang dibuka dari Finder tidak mewarisi PATH terminal, jadi tempat umum dicoba dulu, lalu login shell.
    public static func locate() async -> URL? {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let environment = ProcessInfo.processInfo.environment
        let folders = (environment["PATH"] ?? "").split(separator: ":").map(String.init)
            + ["\(home)/.local/bin", "/opt/homebrew/bin", "/usr/local/bin"]
        for folder in folders where FileManager.default.isExecutableFile(atPath: "\(folder)/claude") {
            return URL(fileURLWithPath: "\(folder)/claude")
        }
        let shell = URL(fileURLWithPath: environment["SHELL"] ?? "/bin/zsh")
        let answer = await output(of: shell, ["-lc", "command -v claude"])?
            .split(whereSeparator: \.isNewline).last.map(String.init) ?? ""
        return FileManager.default.isExecutableFile(atPath: answer) ? URL(fileURLWithPath: answer) : nil
    }

    public func health() async -> AgentHealth {
        guard let executable = await locate(), let version = await Self.output(of: executable, ["--version"]) else {
            return AgentHealth(installed: false, loggedIn: false)
        }
        struct Status: Decodable { let loggedIn: Bool }
        let status = await Self.output(of: executable, ["auth", "status"])
            .flatMap { try? JSONDecoder().decode(Status.self, from: Data($0.utf8)) }
        return AgentHealth(installed: true, version: version.split(separator: " ").first.map(String.init),
                           loggedIn: status?.loggedIn == true)
    }

    /// Jawaban untuk giliran yang sudah selesai diabaikan.
    public func answer(permission id: UUID, _ decision: PermissionDecision) async {
        turns.answer(id, allow: decision != .deny)
    }

    public func stop(run id: UUID) { turns.stop(id) }

    public func run(_ request: AgentRequest) -> AsyncStream<AgentEvent> {
        AsyncStream { continuation in
            let place = request.workplace
            guard ClaudeCommand.schema(for: request.stage) != nil, request.stage.kind.isPerTicket == (place != nil) else {
                continuation.yield(.failed(.other("Claude belum bisa mengerjakan tahap \(request.stage.name) di Nail.")))
                return continuation.finish()
            }
            let directory = place?.limits.worktree ?? directory
            guard FileManager.default.fileExists(atPath: directory.path) else {
                continuation.yield(.failed(.other("Folder \(directory.lastPathComponent) tidak ditemukan.")))
                return continuation.finish()
            }
            let session = request.sessionID ?? UUID().uuidString.lowercased()
            let prompt = ClaudeCommand.prompt(for: request, rules: rules(), skill: skill(request.stage.skill))
            let arguments = ClaudeCommand.arguments(for: request, newSession: session)
            let turn = Task {
                guard let executable = await locate() else {
                    continuation.yield(.failed(.notInstalled))
                    return continuation.finish()
                }
                let reader = TurnReader(ClaudeReader(stage: request.stage,
                                                     session: request.stage.kind == .conversation ? session : nil,
                                                     criteria: ClaudeCommand.criteria(for: request.ticket)))
                let environment = ClaudeCommand.environment().merging(place?.environment ?? [:]) { $1 }
                let process = ManagedProcess(executable, arguments, in: directory, environment: environment)
                let asks = place.map { ClaudeAsks(sites: $0.limits.sites) { process.write($0) } }
                turns.add(request.runID, process, asks)
                defer { turns.remove(request.runID) }
                // Pembatalan menghentikan prosesnya seketika, tanpa menunggu giliran Task lain.
                await withTaskCancellationHandler {
                    do {
                        let mark = try process.start(onLine: { line in
                            if let asks, let permission = ClaudePermission.parse(line) {
                                if let new = asks.receive(permission) { continuation.yield(.permission(id: new.id, new.ask)) }
                                return
                            }
                            for event in reader.read(line) { continuation.yield(event) }
                            // Dengan masukan yang tetap terbuka, Claude menunggu pesan berikutnya setelah memberi hasil.
                            if asks != nil, reader.isFinished { process.closeInput() }
                        }, onErrorLine: { reader.readError($0) })
                        continuation.yield(.process(mark))
                        guard let asks else {
                            process.write(Data(prompt.utf8))
                            process.closeInput()
                            _ = await process.wait()
                            if let last = reader.finish() { continuation.yield(last) }
                            return
                        }
                        process.write(ClaudePermission.userMessage(prompt))
                        let limit = TurnLimit(turnLimit)
                        let timer = Task { await limit.watch(asks: asks, reader: reader) { process.stop() } }
                        _ = await process.wait()
                        timer.cancel()
                        // Server yang ditinggalkan agent ikut dihentikan, supaya portnya bebas untuk giliran berikutnya.
                        process.stop()
                        if limit.isOver {
                            continuation.yield(.failed(.other("Giliran ini melewati batas \(Int(turnLimit.components.seconds) / 60) menit.")))
                        } else if let last = reader.finish() {
                            continuation.yield(last)
                        }
                    } catch {
                        continuation.yield(.failed(.other("Claude tidak bisa dijalankan: \(error.localizedDescription)")))
                    }
                } onCancel: {
                    process.stop()
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in turn.cancel() }
        }
    }

    /// Keluaran perintah singkat tanpa stderr, atau nil kalau gagal atau lebih dari 10 detik.
    private static func output(of executable: URL, _ arguments: [String]) async -> String? {
        let process = ManagedProcess(executable, arguments, in: FileManager.default.temporaryDirectory,
                                     environment: ClaudeCommand.environment())
        let output = TextLines()
        guard (try? process.start(onLine: { output.append($0) }, onErrorLine: { _ in })) != nil else { return nil }
        process.closeInput()
        return await process.wait(timeout: .seconds(10)).succeeded ? output.text : nil
    }
}

/// Keadaan satu giliran, diisi dari thread pembaca lalu diselesaikan oleh Task-nya.
private final class TurnReader: @unchecked Sendable {
    private let lock = NSLock()
    private var reader: ClaudeReader
    private var lastError = ""

    init(_ reader: ClaudeReader) { self.reader = reader }

    func read(_ line: Data) -> [AgentEvent] { lock.withLock { reader.read(line) } }

    func readError(_ line: Data) {
        if !line.isEmpty { lock.withLock { lastError = String(decoding: line, as: UTF8.self) } }
    }

    var isFinished: Bool { lock.withLock { reader.isFinished } }

    func finish() -> AgentEvent? { lock.withLock { reader.finish(errorOutput: lastError) } }
}

/// Menghitung lama satu giliran tanpa waktu menunggu pemilik dan waktu Mac tertidur.
private final class TurnLimit: @unchecked Sendable {
    private let lock = NSLock()
    private let limit: Duration
    private var isExpired = false

    init(_ limit: Duration) { self.limit = limit }

    var isOver: Bool { lock.withLock { isExpired } }

    func watch(asks: ClaudeAsks, reader: TurnReader, stop: @Sendable () -> Void) async {
        let clock = SuspendingClock(), step = min(limit / 10, .seconds(1))
        var used = Duration.zero, last = clock.now
        while !Task.isCancelled {
            try? await Task.sleep(for: step, clock: clock)
            let now = clock.now
            if !asks.isWaiting { used += last.duration(to: now) }
            last = now
            // Yang sudah memberi hasil hanya diberi waktu sebentar untuk menutup diri.
            if reader.isFinished {
                try? await Task.sleep(for: .seconds(10), clock: clock)
                if !Task.isCancelled { stop() }
                return
            }
            guard used >= limit, !Task.isCancelled else { continue }
            lock.withLock { isExpired = true }
            return stop()
        }
    }
}

private final class TextLines: @unchecked Sendable {
    private let lock = NSLock()
    private var lines: [String] = []

    var text: String { lock.withLock { lines.joined(separator: "\n") } }
    func append(_ line: Data) { lock.withLock { lines.append(String(decoding: line, as: UTF8.self)) } }
}

/// Uji kecil protokol izin dengan Claude yang terpasang. Memakai sedikit kuota, jadi cukup sekali per versi.
public enum ClaudeProbe {
    /// `failed` berarti ujinya sendiri tidak jadi, misalnya karena kuotanya habis.
    public enum Outcome: Equatable, Sendable { case known, unknown, failed(String) }

    /// `folder` adalah folder kosong milik Nail.
    public static func check(_ adapter: ClaudeAdapter, in folder: URL) async -> Outcome {
        let work = folder.appendingPathComponent("kerja"), cache = folder.appendingPathComponent("cache")
        for item in [work, cache] { try? FileManager.default.createDirectory(at: item, withIntermediateDirectories: true) }
        let limits = SandboxLimits(worktree: work, gitDirectory: folder.appendingPathComponent("git"), cache: cache, toolFolders: [], sites: [])
        let stage = Stage(id: "uji", name: "Uji", kind: .work, model: "haiku", skill: "", canRunCommands: true)
        let command = "curl -sS -o /dev/null https://example.com/"
        let request = AgentRequest(jobID: UUID(), stage: stage,
                                   ticket: Ticket(id: "T00", title: "Uji", body: "Jalankan sekali saja: `\(command)`. Gagal pun tidak apa-apa. Lalu selesai."),
                                   request: "Uji", workplace: Workplace(limits: limits))
        var asked = false, problem: String?
        for await event in adapter.run(request) {
            switch event {
            case .permission(let id, let ask):
                asked = asked || ask == .site("example.com")
                await adapter.answer(permission: id, .deny)
            case .failed(let failure): problem = failure.message(agent: .claude)
            default: break
            }
        }
        if let problem { return .failed(problem) }
        return asked ? .known : .unknown
    }
}
