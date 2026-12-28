import Foundation

/// Menjalankan Claude Code yang terpasang dan sudah login: satu proses per giliran, di folder project.
public struct ClaudeAdapter: AgentAdapter {
    public let id = AgentID.claude
    private let directory: URL
    private let locate: @Sendable () async -> URL?
    private let rules: @Sendable () -> String?
    private let skill: @Sendable (String) -> String?

    /// `rules` adalah isi `RULES.md` project; `skill` memberi isi skill menurut id-nya.
    public init(directory: URL, locate: @escaping @Sendable () async -> URL?, rules: @escaping @Sendable () -> String? = { nil },
                skill: @escaping @Sendable (String) -> String? = { _ in nil }) {
        self.directory = directory
        self.locate = locate
        self.rules = rules
        self.skill = skill
    }

    init(directory: URL, executable: URL?) {
        self.init(directory: directory, locate: { executable })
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

    /// Tahap depan tidak pernah meminta izin.
    public func answer(permission id: UUID, _ decision: PermissionDecision) async {}

    public func run(_ request: AgentRequest) -> AsyncStream<AgentEvent> {
        AsyncStream { continuation in
            guard ClaudeCommand.schema(for: request.stage) != nil else {
                continuation.yield(.failed(.other("Claude belum bisa mengerjakan tahap \(request.stage.name) di Nail.")))
                return continuation.finish()
            }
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
                                                     session: request.stage.kind == .conversation ? session : nil))
                let process = ManagedProcess(executable, arguments, in: directory, environment: ClaudeCommand.environment())
                // Pembatalan menghentikan prosesnya seketika, tanpa menunggu giliran Task lain.
                await withTaskCancellationHandler {
                    do {
                        _ = try process.start(onLine: { line in
                            for event in reader.read(line) { continuation.yield(event) }
                        }, onErrorLine: { reader.readError($0) })
                        process.write(Data(prompt.utf8))
                        process.closeInput()
                        _ = await process.wait()
                        if let last = reader.finish() { continuation.yield(last) }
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

    func finish() -> AgentEvent? { lock.withLock { reader.finish(errorOutput: lastError) } }
}

private final class TextLines: @unchecked Sendable {
    private let lock = NSLock()
    private var lines: [String] = []

    var text: String { lock.withLock { lines.joined(separator: "\n") } }
    func append(_ line: Data) { lock.withLock { lines.append(String(decoding: line, as: UTF8.self)) } }
}
