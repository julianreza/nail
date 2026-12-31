import Foundation

/// Google Stitch lewat server MCP-nya. Servernya HTTP biasa, jadi Nail memanggilnya langsung:
/// tanpa CLI agent dan tanpa kuota agent. Kuncinya hanya dikirim ke alamat ini.
public struct StitchClient: Sendable {
    public typealias Transport = @Sendable (URLRequest) async throws -> (Data, Int)

    static let endpoint = URL(string: "https://stitch.googleapis.com/mcp")!

    private let key: @Sendable () async -> String?
    private let transport: Transport

    public init(key: @escaping @Sendable () async -> String?, transport: @escaping Transport = Self.network) {
        self.key = key
        self.transport = transport
    }

    /// Satu layar bisa memakan beberapa menit; Stitch meminta permintaannya tidak diulang.
    public static let network: Transport = { request in
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 600
        let session = URLSession(configuration: config)
        defer { session.finishTasksAndInvalidate() }
        let (data, response) = try await session.data(for: request)
        return (data, (response as? HTTPURLResponse)?.statusCode ?? 0)
    }

    struct Screen: Decodable, Equatable {
        struct File: Decodable, Equatable { let name: String }
        let name: String
        let title: String?
        let deviceType: String?
        /// Kosong untuk gambar pendukung yang ikut dibuat Stitch.
        let htmlCode: File?
    }

    struct Output {
        var screens: [Screen] = []
        var text = ""
    }

    /// Permintaan tanpa kuota, untuk memeriksa kuncinya.
    public func check() async throws {
        _ = try await call("list_projects", Arguments(), as: Ignored.self)
    }

    func createProject(title: String) async throws -> String {
        let project = try await call("create_project", Arguments(title: title), as: Named.self)
        return project.name.replacingOccurrences(of: "projects/", with: "")
    }

    func generate(project: String, prompt: String, wide: Bool) async throws -> Output {
        try await design("generate_screen_from_text", Arguments(
            projectId: project, prompt: prompt, deviceType: Self.device(wide)))
    }

    func edit(project: String, screen: String, prompt: String, wide: Bool) async throws -> Output {
        try await design("edit_screens", Arguments(
            projectId: project, prompt: prompt, selectedScreenIds: [screen], deviceType: Self.device(wide)))
    }

    private static func device(_ wide: Bool) -> String { wide ? "DESKTOP" : "MOBILE" }

    func html(file: String) async throws -> String {
        try await call("download_file", Arguments(name: file), as: Page.self).html
    }

    // MARK: - JSON-RPC

    private struct Arguments: Encodable {
        var title: String?
        var name: String?
        var projectId: String?
        var prompt: String?
        var selectedScreenIds: [String]?
        var deviceType: String?
    }

    private struct Call: Encodable {
        struct Params: Encodable {
            let name: String
            let arguments: Arguments
        }
        let jsonrpc = "2.0"
        let id = 1
        let method = "tools/call"
        let params: Params
    }

    private struct Reply<Value: Decodable>: Decodable {
        struct Result: Decodable { let structuredContent: Value? }
        let result: Result?
    }

    private struct Problem: Decodable {
        struct Result: Decodable {
            struct Content: Decodable { let text: String? }
            let isError: Bool?
            let content: [Content]?
        }
        struct Failure: Decodable { let message: String? }
        let result: Result?
        let error: Failure?

        var message: String? {
            if let error { return error.message ?? "" }
            guard result?.isError == true else { return nil }
            return result?.content?.compactMap(\.text).joined(separator: " ") ?? ""
        }
    }

    private struct Ignored: Decodable {}
    private struct Named: Decodable { let name: String }
    private struct Page: Decodable { let html: String }
    private struct Generated: Decodable {
        struct Component: Decodable {
            struct Design: Decodable { let screens: [Screen]? }
            let design: Design?
            let text: String?
        }
        let outputComponents: [Component]?
    }

    private func design(_ tool: String, _ arguments: Arguments) async throws -> Output {
        let generated = try await call(tool, arguments, as: Generated.self)
        var output = Output()
        for component in generated.outputComponents ?? [] {
            output.screens += (component.design?.screens ?? []).filter { $0.htmlCode != nil }
            if let text = component.text { output.text += (output.text.isEmpty ? "" : "\n\n") + text }
        }
        guard !output.screens.isEmpty else { throw AgentFailure.other("Stitch tidak mengirim layar") }
        return output
    }

    private func call<Value: Decodable>(_ tool: String, _ arguments: Arguments, as type: Value.Type) async throws -> Value {
        guard let key = await key(), !key.isEmpty else {
            throw AgentFailure.other("Kunci Stitch belum diisi di Setting")
        }
        var request = URLRequest(url: Self.endpoint)
        request.httpMethod = "POST"
        request.timeoutInterval = 600
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json, text/event-stream", forHTTPHeaderField: "Accept")
        request.setValue(key, forHTTPHeaderField: "X-Goog-Api-Key")
        request.httpBody = try JSONEncoder().encode(Call(params: .init(name: tool, arguments: arguments)))

        let data: Data, status: Int
        do {
            (data, status) = try await transport(request)
        } catch let error as URLError where error.code != .cancelled {
            throw AgentFailure.other(error.code == .timedOut
                ? "Stitch terlalu lama menjawab" : "Stitch tidak bisa dihubungi. Periksa internet.")
        }
        let problem = (try? JSONDecoder().decode(Problem.self, from: data))?.message
        if status == 401 || status == 403 { throw AgentFailure.other("Kunci Stitch ditolak. Periksa di Setting.") }
        if status == 429 || problem.map(Self.isQuota) == true { throw AgentFailure.quotaExceeded }
        if let problem { throw AgentFailure.other("Stitch menolak: \(problem.prefix(200))") }
        guard status == 200, let value = try? JSONDecoder().decode(Reply<Value>.self, from: data).result?.structuredContent else {
            throw AgentFailure.other("Jawaban Stitch tidak terbaca (\(status))")
        }
        return value
    }

    private static func isQuota(_ message: String) -> Bool {
        let text = message.lowercased()
        return ["quota", "resource_exhausted", "resource exhausted", "rate limit"].contains { text.contains($0) }
    }
}

/// Menjalankan tahap Desain UI dengan Stitch: layar baru, atau revisi layar yang dikomentari.
public struct StitchAdapter: AgentAdapter {
    /// Menjadikan HTML Stitch berdiri sendiri. Mengembalikan juga jumlah berkas yang gagal diambil.
    public typealias Localize = @Sendable (String) async throws -> (html: String, missing: Int)

    public let id = AgentID.stitch
    private let client: StitchClient
    private let readsDocuments: Bool
    private let localize: Localize

    /// `readsDocuments` mati selama tahap sebelumnya masih dikerjakan agent contoh, supaya isi
    /// dokumen contoh tidak ikut menentukan desain.
    public init(client: StitchClient, readsDocuments: Bool, localize: @escaping Localize) {
        self.client = client
        self.readsDocuments = readsDocuments
        self.localize = localize
    }

    public func health() async -> AgentHealth {
        AgentHealth(installed: true, loggedIn: (try? await client.check()) != nil)
    }

    public func answer(permission id: UUID, _ decision: PermissionDecision) async {}

    public func run(_ request: AgentRequest) -> AsyncStream<AgentEvent> {
        AsyncStream { continuation in
            let task = Task {
                do {
                    let result = try await design(request) { continuation.yield(.activity($0)) }
                    continuation.yield(.finished(result))
                } catch let failure as AgentFailure {
                    continuation.yield(.failed(failure))
                } catch {
                    continuation.yield(.failed(.interrupted))
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    private func design(_ request: AgentRequest, log: @Sendable (String) -> Void) async throws -> AgentResult {
        let current = request.designs[request.stage.id] ?? []
        let commented = current.filter { screen in request.comments.contains { $0.isFor(screen) } }
        let ours = commented.compactMap { screen in Self.reference(screen.id).map { (screen, $0) } }

        guard !ours.isEmpty, ours.count == commented.count else {
            log("Membuat project Stitch")
            let project = try await client.createProject(title: String(request.request.prefix(60)))
            log("Menggambar layar, bisa beberapa menit")
            let output = try await client.generate(project: project, prompt: prompt(for: request),
                                                   wide: request.request.localizedCaseInsensitiveContains("desktop"))
            var screens: [DesignScreen] = []
            for screen in output.screens { screens.append(try await fetch(screen, name: nil, log: log)) }
            return .design(notes(output, screens), screens: screens)
        }

        // Satu permintaan per layar, supaya hasilnya pasti menggantikan layar yang benar.
        var screens = current
        var texts: [String] = []
        for (old, reference) in ours {
            log("Merevisi \(old.name), bisa beberapa menit")
            let output = try await client.edit(project: reference.project, screen: reference.screen,
                                               prompt: Self.revision(request.comments.filter { $0.isFor(old) }),
                                               wide: old.isWide)
            var new: [DesignScreen] = []
            for (index, screen) in output.screens.enumerated() {
                new.append(try await fetch(screen, name: index == 0 ? old.name : nil, log: log))
            }
            if let index = screens.firstIndex(where: { $0.id == old.id }) {
                screens.replaceSubrange(index...index, with: new)
            }
            texts.append(notes(output, new))
        }
        return .design(texts.joined(separator: "\n\n"), screens: screens)
    }

    private func fetch(_ screen: StitchClient.Screen, name: String?, log: @Sendable (String) -> Void) async throws -> DesignScreen {
        guard let file = screen.htmlCode?.name else { throw AgentFailure.other("Stitch tidak mengirim layar") }
        log("Menyimpan layar ke Mac ini")
        let page = try await localize(try await client.html(file: file))
        if page.missing > 0 { log("\(page.missing) font atau gambar tidak bisa diambil") }
        return DesignScreen(id: screen.name, name: name ?? screen.title ?? "Layar", html: page.html,
                            isWide: screen.deviceType == "DESKTOP")
    }

    private func notes(_ output: StitchClient.Output, _ screens: [DesignScreen]) -> String {
        output.text.isEmpty ? screens.map { "- \($0.name)" }.joined(separator: "\n") : output.text
    }

    private func prompt(for request: AgentRequest) -> String {
        var parts = ["Rancang satu layar antarmuka untuk permintaan ini. Teks di layar memakai bahasa permintaannya.",
                     "Permintaan:\n\(request.request)"]
        if let way = request.stage.role?.usedWay { parts.append("Arahan desain:\n\(way)") }
        if readsDocuments {
            for id in request.stage.inputs {
                if let text = request.documents[id] { parts.append("Dokumen \(id):\n\(text)") }
            }
        }
        if !request.comments.isEmpty { parts.append(Self.revision(request.comments)) }
        return parts.joined(separator: "\n\n")
    }

    static func revision(_ comments: [DesignComment]) -> String {
        let lines = comments.map { "- \($0.label): \($0.text.replacingOccurrences(of: "\n", with: " "))" }
        return (["Revisi sesuai komentar berikut:"] + lines
            + ["", "Ubah hanya yang dikomentari. Bagian lain tetap sama."]).joined(separator: "\n")
    }

    /// "projects/1/screens/2" menjadi project 1 dan layar 2; selain itu bukan buatan Stitch.
    static func reference(_ id: String) -> (project: String, screen: String)? {
        let parts = id.split(separator: "/").map(String.init)
        guard parts.count == 4, parts[0] == "projects", parts[2] == "screens" else { return nil }
        return (parts[1], parts[3])
    }
}
