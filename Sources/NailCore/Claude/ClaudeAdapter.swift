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
            let child = Child(ClaudeCommand.arguments(for: request, newSession: session), in: directory)
            continuation.onTermination = { _ in child.stop() }
            Task {
                guard let executable = await locate() else {
                    continuation.yield(.failed(.notInstalled))
                    return continuation.finish()
                }
                DispatchQueue.global().async {
                    var reader = ClaudeReader(stage: request.stage, session: request.stage.kind == .conversation ? session : nil)
                    do {
                        let errors = try child.run(executable, input: prompt) { line in
                            for event in reader.read(line) { continuation.yield(event) }
                        }
                        if let last = reader.finish(errorOutput: errors) { continuation.yield(last) }
                    } catch {
                        continuation.yield(.failed(.other("Claude tidak bisa dijalankan: \(error.localizedDescription)")))
                    }
                    continuation.finish()
                }
            }
        }
    }

    /// Keluaran perintah singkat, atau nil kalau gagal atau lebih dari 10 detik.
    private static func output(of executable: URL, _ arguments: [String]) async -> String? {
        await withCheckedContinuation { continuation in
            DispatchQueue.global().async {
                let child = Child(arguments, in: FileManager.default.temporaryDirectory)
                DispatchQueue.global().asyncAfter(deadline: .now() + 10) { child.stop() }
                var lines: [String] = []
                let ran = (try? child.run(executable, input: "") { lines.append(String(decoding: $0, as: UTF8.self)) }) != nil
                continuation.resume(returning: ran && child.succeeded ? lines.joined(separator: "\n") : nil)
            }
        }
    }
}

/// Satu proses anak yang bisa dihentikan dari thread mana pun, juga sebelum sempat mulai.
private final class Child: @unchecked Sendable {
    private let process = Process()
    private let lock = NSLock()
    private var isStopped = false
    private var hasStarted = false

    init(_ arguments: [String], in directory: URL) {
        process.arguments = arguments
        process.currentDirectoryURL = directory
        process.environment = ClaudeCommand.environment()
    }

    var succeeded: Bool { process.terminationStatus == 0 }

    /// Memblokir sampai prosesnya selesai. Mengembalikan isi stderr.
    func run(_ executable: URL, input: String, line: (Data) -> Void) throws -> String {
        // Lewat file yang langsung dilepas, bukan pipe: menulis ke proses yang sudah mati akan mematikan app (SIGPIPE).
        let folder = FileManager.default.temporaryDirectory
        let inputFile = folder.appendingPathComponent("nail-\(UUID().uuidString)")
        let errorFile = folder.appendingPathComponent("nail-\(UUID().uuidString)")
        defer { for file in [inputFile, errorFile] { try? FileManager.default.removeItem(at: file) } }
        for (file, text) in [(inputFile, input), (errorFile, "")] {
            guard FileManager.default.createFile(atPath: file.path, contents: Data(text.utf8),
                                                 attributes: [.posixPermissions: 0o600]) else {
                throw CocoaError(.fileWriteUnknown)
            }
        }
        let output = Pipe()
        process.executableURL = executable
        process.standardInput = try FileHandle(forReadingFrom: inputFile)
        process.standardError = try FileHandle(forWritingTo: errorFile)
        process.standardOutput = output
        guard try start() else { return "" }

        var buffer = Data()
        while case let data = output.fileHandleForReading.availableData, !data.isEmpty {
            buffer.append(data)
            while let end = buffer.firstIndex(of: UInt8(ascii: "\n")) {
                line(Data(buffer[buffer.startIndex..<end]))
                buffer = Data(buffer[(end + 1)...])
            }
        }
        if !buffer.isEmpty { line(buffer) }
        process.waitUntilExit()
        return (try? String(contentsOf: errorFile, encoding: .utf8)) ?? ""
    }

    private func start() throws -> Bool {
        lock.lock(); defer { lock.unlock() }
        guard !isStopped else { return false }
        try process.run()
        hasStarted = true
        return true
    }

    func stop() {
        lock.lock(); defer { lock.unlock() }
        isStopped = true
        guard hasStarted, process.isRunning else { return }
        process.terminate()
        // Yang mengabaikan permintaan berhenti dimatikan paksa.
        DispatchQueue.global().asyncAfter(deadline: .now() + 3) { [process] in
            if process.isRunning { kill(process.processIdentifier, SIGKILL) }
        }
    }
}
