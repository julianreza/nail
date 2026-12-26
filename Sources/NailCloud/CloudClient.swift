import Foundation
import NailStore

/// Alamat project Supabase dan kunci yang boleh ada di dalam app.
public struct CloudConfig: Sendable, Equatable {
    public let url: URL, key: String

    /// Hanya https, atau http ke 127.0.0.1 untuk tes lokal. Kuncinya harus publishable key.
    public init?(url: String, key: String) {
        let prefix = "sb_publishable_"
        guard var parts = URLComponents(string: url), let host = parts.host, !host.isEmpty,
              parts.scheme == "https" || (parts.scheme == "http" && host == "127.0.0.1"),
              ["", "/"].contains(parts.path), parts.query == nil, parts.fragment == nil, parts.user == nil, parts.password == nil,
              key.hasPrefix(prefix), key.count > prefix.count,
              key.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || "-_".contains($0)) })
        else { return nil }
        parts.path = ""
        guard let url = parts.url else { return nil }
        self.url = url
        self.key = key
    }
}

/// Tempat menyimpan refresh token.
public protocol SessionStore: Sendable {
    func read() async -> String?
    func save(_ refreshToken: String) async -> Bool
    func delete() async
}

public enum CloudError: Error, Equatable {
    case signedOut, wrongLogin, offline, busy, rejected(String)
}

public struct CloudUser: Sendable, Equatable {
    public let id: UUID, email: String

    public init(id: UUID, email: String) {
        self.id = id
        self.email = email
    }
}

/// Supabase Auth dan Data API lewat HTTP biasa. Sandi hanya ada di permintaan login.
public actor CloudClient {
    public typealias Transport = @Sendable (URLRequest) async throws -> (Data, Int)

    private struct Session {
        let accessToken, refreshToken: String
        let expires: Date
        let user: CloudUser

        /// Dianggap habis semenit lebih awal, supaya tidak habis di perjalanan.
        var isFresh: Bool { expires.timeIntervalSinceNow > 60 }
    }

    private enum State {
        /// Belum diperiksa; mungkin ada refresh token yang tersimpan.
        case unknown
        case signedIn(Session)
        case signedOut
    }

    private let config: CloudConfig
    private let sessions: any SessionStore
    private let transport: Transport

    /// False kalau Keychain menolak refresh token, jadi pemilik harus login lagi setelah Nail ditutup.
    public private(set) var isSessionSaved = true

    private var state = State.unknown
    /// Naik setiap kali pemilik login atau keluar. Hasil dari masa sebelumnya tidak dipakai lagi.
    private(set) var epoch = 0
    /// Refresh token hanya berlaku sekali, jadi semua permintaan menunggu perpanjangan yang sama.
    private var refreshing: Task<Result<Session?, CloudError>, Never>?
    /// Penulisan terakhir ke `sessions`. Penulisan berikutnya mengantre di belakangnya.
    private var storing: Task<Void, Never>?

    public init(config: CloudConfig, sessions: any SessionStore, transport: @escaping Transport = CloudClient.network) {
        self.config = config
        self.sessions = sessions
        self.transport = transport
    }

    private static let connection = URLSession(configuration: .ephemeral, delegate: NoRedirect(), delegateQueue: nil)

    public static let network: Transport = { request in
        let (data, response) = try await connection.data(for: request)
        return (data, (response as? HTTPURLResponse)?.statusCode ?? 0)
    }

    // MARK: - Login

    public func signIn(email: String, password: String) async throws(CloudError) -> CloudUser {
        let started = epoch
        let (data, status) = try await send(tokenRequest("password", ["email": email, "password": password]))
        if status == 400, Problem(data)?.error_code == "invalid_credentials" { throw .wrongLogin }
        let session = try Self.session(data, status)
        try ensureCurrent(started)
        epoch += 1
        refreshing = nil
        state = .signedIn(session)
        let current = epoch
        await store(session.refreshToken)
        try ensureCurrent(current)
        return session.user
    }

    /// Melanjutkan sesi yang tersimpan; nil kalau tidak ada.
    public func resume() async throws(CloudError) -> CloudUser? {
        if case .signedOut = state { return nil }
        return try await currentSession(epoch)?.user
    }

    /// Sesi di Mac selalu berakhir, juga saat server tidak bisa dihubungi.
    public func signOut() async {
        var last: Session?
        if case .signedIn(let session) = state { last = session }
        epoch += 1
        refreshing = nil
        await endSession()
        if let last {
            _ = try? await send(request("POST", "/auth/v1/logout", [("scope", "local")], token: last.accessToken))
        }
    }

    // MARK: - Data

    /// Baris yang pernah ditandai terhapus menjadi aktif lagi.
    public func upsert(_ rows: [CloudRow]) async throws(CloudError) {
        let started = epoch
        for table in CloudTable.allCases {
            let values = rows.filter { $0.table == table }.map { $0.values.merging(["deleted_at": .null]) { $1 } }
            guard !values.isEmpty else { continue }
            try await write("POST", table, [("on_conflict", (["user_id"] + table.keyColumns).joined(separator: ","))],
                            encoded(values), prefer: "resolution=merge-duplicates,return=minimal", started)
        }
    }

    public func markDeleted(_ rows: [UploadedRow], in table: CloudTable) async throws(CloudError) {
        let started = epoch
        // Semua kunci dibaca dulu, supaya kunci yang rusak tidak menghentikan kiriman di tengah jalan.
        var filters: [String] = []
        for row in rows { filters.append(try Self.filter(row, in: table)) }
        // Filternya ada di alamat, jadi dibagi supaya alamatnya tidak terlalu panjang.
        var group: [String] = [], length = 0
        for filter in filters {
            let size = percentEncoded(filter + ",").utf8.count
            if !group.isEmpty, length + size > 4000 {
                try await markDeleted(table, [("or", "(\(group.joined(separator: ",")))")], started)
                (group, length) = ([], 0)
            }
            group.append(filter)
            length += size
        }
        if !group.isEmpty { try await markDeleted(table, [("or", "(\(group.joined(separator: ",")))")], started) }
    }

    /// `jobs` adalah pekerjaan yang barisnya tidak boleh ditandai.
    public func markAllDeleted(in table: CloudTable, except jobs: Set<UUID>) async throws(CloudError) {
        var query = [("deleted_at", "is.null")]
        let column: String? = switch table {
        case .projects, .workflows: nil
        case .jobs: "id"
        case .messages, .questions, .documents, .comments, .runs, .attention: "job_id"
        }
        // Semua id ada di satu alamat, jadi hanya untuk sedikit pekerjaan; sekitar 200 id mencapai batas 8 KB.
        if let column, !jobs.isEmpty {
            query.append((column, "not.in.(\(jobs.map(\.uuidString).sorted().joined(separator: ",")))"))
        }
        try await markDeleted(table, query, epoch)
    }

    private func markDeleted(_ table: CloudTable, _ filter: [(String, String)], _ started: Int) async throws(CloudError) {
        let now = Date.now.formatted(Date.ISO8601FormatStyle(includingFractionalSeconds: true))
        try await write("PATCH", table, filter, encoded(["deleted_at": now]), prefer: "return=minimal", started)
    }

    /// Syarat PostgREST yang hanya cocok dengan satu baris. Nilainya teks bebas, jadi selalu dikutip.
    private static func filter(_ row: UploadedRow, in table: CloudTable) throws(CloudError) -> String {
        guard let values = try? JSONDecoder().decode([String].self, from: Data(row.key.utf8)),
              values.count == table.keyColumns.count
        else { throw .rejected("Kunci baris \(table.rawValue) tidak terbaca") }
        let terms = zip(table.keyColumns, values).map { column, value in
            let escaped = value.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
            return "\(column).eq.\"\(escaped)\""
        }
        return terms.count == 1 ? terms[0] : "and(\(terms.joined(separator: ",")))"
    }

    private func write(_ method: String, _ table: CloudTable, _ query: [(String, String)], _ body: Data,
                       prefer: String, _ started: Int) async throws(CloudError) {
        var rejected: String?
        for _ in 0..<2 {
            guard let session = try await currentSession(started, rejected: rejected) else { throw .signedOut }
            var request = request(method, "/rest/v1/\(table.rawValue)", query, body: body, token: session.accessToken)
            request.setValue(prefer, forHTTPHeaderField: "Prefer")
            let (data, status) = try await send(request)
            if (200..<300).contains(status) { return }
            guard status == 401 else { throw Self.failure(data, status) }
            rejected = session.accessToken
        }
        // Token yang baru diperpanjang pun ditolak.
        try ensureCurrent(started)
        if case .signedIn(let session) = state, session.accessToken == rejected { await endSession() }
        // Pemilik bisa saja login lagi selama sesi lama dihapus.
        try ensureCurrent(started)
        throw .signedOut
    }

    // MARK: - Sesi

    /// Sesi yang siap dipakai, diperpanjang dulu kalau habis atau tokennya baru saja ditolak server.
    /// Nil kalau tidak ada sesi tersimpan.
    private func currentSession(_ started: Int, rejected: String? = nil) async throws(CloudError) -> Session? {
        try ensureCurrent(started)
        let session: Session?
        switch state {
        case .signedOut:
            throw .signedOut
        case .signedIn(let current) where current.isFresh && current.accessToken != rejected:
            // Refresh token-nya harus tersimpan sebelum data dikirim.
            await storing?.value
            session = current
        default:
            let task = refreshing ?? Task { await refresh(started) }
            refreshing = task
            let result = await task.value
            try ensureCurrent(started)
            session = try result.get()
        }
        try ensureCurrent(started)
        return session
    }

    private func refresh(_ started: Int) async -> Result<Session?, CloudError> {
        defer { if epoch == started { refreshing = nil } }
        let token: String?
        if case .signedIn(let session) = state { token = session.refreshToken } else { token = await sessions.read() }
        do throws(CloudError) {
            try ensureCurrent(started)
            guard let token, !token.isEmpty else { return .success(nil) }
            let (data, status) = try await send(tokenRequest("refresh_token", ["refresh_token": token]))
            try ensureCurrent(started)
            if [400, 401, 403].contains(status) {
                // Gateway atau proxy juga bisa menolak, dan itu tidak berarti sesinya berakhir.
                guard Self.isFromAuth(data) else { throw .busy }
                await endSession()
                throw .signedOut
            }
            let session = try Self.session(data, status)
            if case .signedOut = state { throw .signedOut }
            state = .signedIn(session)
            await store(session.refreshToken)
            return .success(session)
        } catch {
            return .failure(error)
        }
    }

    /// Gagal kalau pemilik keluar atau login lagi sejak `started`.
    private func ensureCurrent(_ started: Int) throws(CloudError) {
        guard epoch != started else { return }
        if case .signedOut = state { throw .signedOut }
        throw .busy
    }

    private func endSession() async {
        state = .signedOut
        await store(nil)
    }

    /// Ditulis berurutan, supaya token lama tidak tersimpan sesudah token baru atau sesudah keluar.
    private func store(_ refreshToken: String?) async {
        let task = Task { [sessions, storing] in
            await storing?.value
            if let refreshToken, await sessions.save(refreshToken) {
                isSessionSaved = true
            } else {
                // Juga saat gagal menyimpan: token yang lebih lama sudah terpakai atau milik akun lain.
                await sessions.delete()
                isSessionSaved = refreshToken == nil
            }
        }
        storing = task
        await task.value
    }

    // MARK: - HTTP

    private func tokenRequest(_ grant: String, _ body: [String: String]) -> URLRequest {
        request("POST", "/auth/v1/token", [("grant_type", grant)], body: encoded(body))
    }

    private func request(_ method: String, _ path: String, _ query: [(String, String)], body: Data? = nil,
                         token: String? = nil) -> URLRequest {
        let query = query.map { "\($0)=\(percentEncoded($1))" }.joined(separator: "&")
        var request = URLRequest(url: URL(string: "\(config.url.absoluteString)\(path)?\(query)")!, timeoutInterval: 30)
        request.httpMethod = method
        request.httpBody = body
        request.setValue(config.key, forHTTPHeaderField: "apikey")
        if body != nil { request.setValue("application/json", forHTTPHeaderField: "Content-Type") }
        if let token { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        return request
    }

    private func send(_ request: URLRequest) async throws(CloudError) -> (Data, Int) {
        do { return try await transport(request) } catch { throw .offline }
    }

    private static func session(_ data: Data, _ status: Int) throws(CloudError) -> Session {
        struct Reply: Decodable {
            struct User: Decodable { let id: UUID, email: String? }
            let access_token, refresh_token: String
            let expires_in: Double
            let user: User
        }
        guard (200..<300).contains(status) else { throw failure(data, status) }
        guard let reply = try? JSONDecoder().decode(Reply.self, from: data) else {
            throw .rejected("Jawaban Supabase tidak terbaca (HTTP \(status))")
        }
        return Session(accessToken: reply.access_token, refreshToken: reply.refresh_token,
                       expires: Date(timeIntervalSinceNow: reply.expires_in),
                       user: CloudUser(id: reply.user.id, email: reply.user.email ?? ""))
    }

    /// Auth mengisi `msg`, Data API mengisi `message`.
    private struct Problem: Decodable {
        let error_code, msg, message: String?

        init?(_ data: Data) {
            guard let problem = try? JSONDecoder().decode(Self.self, from: data) else { return nil }
            self = problem
        }
    }

    /// Auth menyertakan `error_code`, atau `error` dan `error_description` untuk penolakan berbentuk OAuth.
    private static func isFromAuth(_ data: Data) -> Bool {
        struct OAuthProblem: Decodable { let error, error_description: String }
        if let code = Problem(data)?.error_code, !code.isEmpty { return true }
        return (try? JSONDecoder().decode(OAuthProblem.self, from: data)) != nil
    }

    private static func failure(_ data: Data, _ status: Int) -> CloudError {
        if status == 408 || status == 429 || (500..<600).contains(status) { return .busy }
        let problem = Problem(data)
        let message = (problem?.msg ?? problem?.message ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return .rejected(message.isEmpty ? "HTTP \(status)" : message)
    }
}

/// Pengalihan ditolak supaya token tidak terkirim ke alamat lain.
final class NoRedirect: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest) async -> URLRequest? { nil }
}

private let unreserved = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")

private func percentEncoded(_ text: String) -> String {
    text.addingPercentEncoding(withAllowedCharacters: unreserved)!
}
