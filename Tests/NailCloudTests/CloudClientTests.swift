import Foundation
import Synchronization
import Testing
@testable import NailCloud
import NailStore

private let password = "sandi-uji-7Q"
private let owner = CloudUser(id: UUID(uuidString: "6F0C7C0E-0000-4000-8000-000000000001")!, email: "uji@example.com")
private let invalidLogin = #"{"code":400,"error_code":"invalid_credentials","msg":"Invalid login credentials"}"#

private final class Events: Sendable {
    private let list = Mutex<[String]>([])
    var all: [String] { list.withLock { $0 } }
    func add(_ event: String) { list.withLock { $0.append(event) } }
}

/// Keychain tiruan. `saving` dan `deleting` dijalankan lebih dulu, untuk memperlambatnya.
private actor MemorySessions: SessionStore {
    private(set) var token: String?
    private var works: Bool
    private let events: Events
    private let saving: @Sendable (String) async -> Void
    private let deleting: @Sendable () async -> Void

    init(_ token: String? = nil, works: Bool = true, events: Events = Events(),
         saving: @escaping @Sendable (String) async -> Void = { _ in },
         deleting: @escaping @Sendable () async -> Void = {}) {
        self.token = token
        self.works = works
        self.events = events
        self.saving = saving
        self.deleting = deleting
    }

    func setWorks(_ works: Bool) { self.works = works }

    func read() -> String? { token }

    func save(_ refreshToken: String) async -> Bool {
        await saving(refreshToken)
        guard works else { return false }
        token = refreshToken
        events.add("simpan \(refreshToken)")
        return true
    }

    func delete() async {
        await deleting()
        token = nil
        events.add("hapus")
    }
}

/// Pintu yang menahan permintaan sampai dibuka tes.
private actor Gate {
    private var isOpen = false, arrivals = 0
    private var waiting: [CheckedContinuation<Void, Never>] = []
    private var watching: [CheckedContinuation<Void, Never>] = []

    func pass() async {
        arrivals += 1
        watching.forEach { $0.resume() }
        watching = []
        if !isOpen { await withCheckedContinuation { waiting.append($0) } }
    }

    func arrived() async {
        if arrivals == 0 { await withCheckedContinuation { watching.append($0) } }
    }

    func open() {
        isOpen = true
        waiting.forEach { $0.resume() }
        waiting = []
    }
}

/// Meniru Auth dan Data API: refresh token hanya berlaku sekali, dan hanya token akses terakhir yang diterima.
private actor Server {
    typealias Reply = @Sendable (URLRequest) async throws -> (Int, String)?

    private(set) var requests: [URLRequest] = []
    private var issued: Int
    private var lifetimes: [Int]
    private var special: Reply
    private let events: Events

    /// `issued: 1` berarti token `r1` sudah pernah diberikan. `lifetimes` adalah `expires_in` berurutan.
    init(issued: Int = 0, lifetimes: [Int] = [], events: Events = Events(), special: @escaping Reply = { _ in nil }) {
        self.issued = issued
        self.lifetimes = lifetimes
        self.events = events
        self.special = special
    }

    nonisolated var transport: CloudClient.Transport { { try await self.answer($0) } }

    func reply(_ special: @escaping Reply) { self.special = special }

    var refreshes: Int { requests.count { $0.isRefresh } }
    var writes: [URLRequest] { requests.filter { $0.url!.path.hasPrefix("/rest/") } }

    private func answer(_ request: URLRequest) async throws -> (Data, Int) {
        requests.append(request)
        events.add("\(request.httpMethod!) \(request.url!.path)")
        let (status, body) = try await special(request) ?? normalReply(request)
        return (Data(body.utf8), status)
    }

    private func normalReply(_ request: URLRequest) -> (Int, String) {
        if request.url!.path == "/auth/v1/token" { return token(request) }
        return request.bearer == "Bearer a\(issued)" ? (204, "") : (401, #"{"code":"PGRST303","message":"JWT expired"}"#)
    }

    private func token(_ request: URLRequest) -> (Int, String) {
        if request.isRefresh, request.json["refresh_token"] as? String != "r\(issued)" {
            return (400, #"{"code":400,"error_code":"refresh_token_already_used","msg":"Invalid Refresh Token: Already Used"}"#)
        }
        issued += 1
        let lifetime = lifetimes.isEmpty ? 3600 : lifetimes.removeFirst()
        return (200, """
            {"access_token":"a\(issued)","token_type":"bearer","expires_in":\(lifetime),"refresh_token":"r\(issued)",
             "user":{"id":"\(owner.id.uuidString.lowercased())","email":"\(owner.email)"}}
            """)
    }
}

private extension URLRequest {
    var isRefresh: Bool { url!.query() == "grant_type=refresh_token" }
    var bearer: String? { value(forHTTPHeaderField: "Authorization") }
    var json: [String: Any] { (try? JSONSerialization.jsonObject(with: httpBody ?? Data()) as? [String: Any]) ?? [:] }
    func filter(_ name: String) -> String? {
        URLComponents(url: url!, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == name }?.value
    }
}

private func makeClient(_ server: Server, _ sessions: MemorySessions = MemorySessions()) -> CloudClient {
    CloudClient(config: CloudConfig(url: "https://uji.supabase.co", key: "sb_publishable_uji")!,
                sessions: sessions, transport: server.transport)
}

private func signedIn(_ server: Server, _ sessions: MemorySessions = MemorySessions()) async throws -> CloudClient {
    let client = makeClient(server, sessions)
    _ = try await client.signIn(email: owner.email, password: password)
    return client
}

private func project(_ name: String = "kasir") -> CloudRow {
    CloudRow(table: .projects, jobID: nil, values: ["id": .text("P1"), "name": .text(name), "position": .int(0)])
}

private func uploaded(_ table: CloudTable, _ key: String...) -> UploadedRow {
    UploadedRow(table: table.rawValue, key: String(decoding: encoded(key), as: UTF8.self), jobID: "", hash: "")
}

@Suite struct CloudClientTests {
    // MARK: - Alamat dan kunci

    @Test func configAcceptsOnlyHTTPSAndPublishableKeys() {
        #expect(CloudConfig(url: "https://uji.supabase.co/", key: "sb_publishable_a-B_1")?.url.absoluteString == "https://uji.supabase.co")
        #expect(CloudConfig(url: "http://127.0.0.1:54321", key: "sb_publishable_a")?.url.absoluteString == "http://127.0.0.1:54321")
        for url in ["http://uji.supabase.co", "http://localhost:54321", "http://127.0.0.1.contoh.com", "http://127.0.0.1@contoh.com",
                    "ftp://127.0.0.1", "uji.supabase.co", "https://", "", "https://uji.supabase.co/rest/v1", "https://uji.supabase.co?a=b"] {
            #expect(CloudConfig(url: url, key: "sb_publishable_a") == nil, "\(url)")
        }
        for key in ["sb_secret_a", "eyJhbGciOiJIUzI1NiJ9.a.b", "", "sb_publishable_", "sb_publishable_a\nb", " sb_publishable_a"] {
            #expect(CloudConfig(url: "https://uji.supabase.co", key: key) == nil, "\(key)")
        }
    }

    // MARK: - Login

    @Test func signInSendsThePasswordOnlyInTheBody() async throws {
        let server = Server(), sessions = MemorySessions()
        let user = try await makeClient(server, sessions).signIn(email: owner.email, password: password)

        #expect(user == owner)
        #expect(await sessions.token == "r1")
        let request = try #require(await server.requests.first)
        #expect(request.httpMethod == "POST")
        #expect(request.url?.absoluteString == "https://uji.supabase.co/auth/v1/token?grant_type=password")
        #expect(request.json as? [String: String] == ["email": owner.email, "password": password])
        #expect(request.value(forHTTPHeaderField: "apikey") == "sb_publishable_uji")
        #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/json")
        // Publishable key bukan JWT, jadi tidak dikirim sebagai Bearer.
        #expect(request.bearer == nil)
        #expect(request.timeoutInterval == 30)
    }

    @Test(arguments: [
        (400, invalidLogin, CloudError.wrongLogin),
        (400, #"{"code":400,"error_code":"email_not_confirmed","msg":"Email not confirmed"}"#, .rejected("Email not confirmed")),
        (401, #"{"message":"Invalid API key"}"#, .rejected("Invalid API key")),
        (422, "<html>", .rejected("HTTP 422")),
        (400, #"{"msg":" "}"#, .rejected("HTTP 400")),
        (200, "<html>", .rejected("Jawaban Supabase tidak terbaca (HTTP 200)")),
        (302, "", .rejected("HTTP 302")),
        (408, "", .busy), (429, #"{"msg":"Request rate limit reached"}"#, .busy), (500, "", .busy), (503, "", .busy), (599, "", .busy),
    ])
    func signInFailures(status: Int, body: String, expected: CloudError) async {
        let server = Server { _ in (status, body) }, sessions = MemorySessions()
        let error = await #expect(throws: CloudError.self) {
            try await makeClient(server, sessions).signIn(email: owner.email, password: password)
        }
        #expect(error == expected)
        #expect(await sessions.token == nil)
        #expect(!String(reflecting: error).contains(password))
        #expect(await server.requests.allSatisfy { !$0.url!.absoluteString.contains(password) })
    }

    @Test func signInWithoutInternetIsOffline() async {
        let server = Server { _ in throw URLError(.notConnectedToInternet) }
        await #expect(throws: CloudError.offline) {
            try await makeClient(server).signIn(email: owner.email, password: password)
        }
    }

    @Test func aFailedSaveDoesNotFailTheLogin() async throws {
        let server = Server(), client = try await signedIn(server, MemorySessions(works: false))
        try await client.upsert([project()])
        #expect(await server.writes.count == 1)
    }

    @Test func aFailedSaveForgetsTheOlderAccount() async throws {
        // Token akun lama masih tersimpan karena sesinya dibuka saat internet putus.
        let server = Server(issued: 1) { _ in throw URLError(.notConnectedToInternet) }
        let sessions = MemorySessions("r1", works: false), client = makeClient(server, sessions)
        await #expect(throws: CloudError.offline) { try await client.resume() }
        await server.reply { _ in nil }
        #expect(try await client.signIn(email: owner.email, password: password) == owner)
        #expect(await sessions.token == nil)
        #expect(try await makeClient(server, sessions).resume() == nil)
    }

    @Test func theClientTellsWhetherTheSessionIsSaved() async throws {
        let server = Server(lifetimes: [0, 0]), sessions = MemorySessions(works: false)
        let client = makeClient(server, sessions)
        #expect(await client.isSessionSaved)
        _ = try await client.signIn(email: owner.email, password: password)
        #expect(await !client.isSessionSaved)

        await sessions.setWorks(true)
        try await client.upsert([project()])
        #expect(await client.isSessionSaved)
        #expect(await sessions.token == "r2")

        await sessions.setWorks(false)
        try await client.upsert([project()])
        #expect(await !client.isSessionSaved)
        #expect(await sessions.token == nil)

        await client.signOut()
        #expect(await client.isSessionSaved)
    }

    // MARK: - Membuka lagi sesi

    @Test func resumeWithoutAStoredSessionSendsNothing() async throws {
        let server = Server()
        #expect(try await makeClient(server).resume() == nil)
        #expect(await server.requests.isEmpty)
    }

    @Test func resumeRotatesTheStoredToken() async throws {
        let server = Server(issued: 1), sessions = MemorySessions("r1")
        #expect(try await makeClient(server, sessions).resume() == owner)
        #expect(await sessions.token == "r2")
        let request = try #require(await server.requests.first)
        #expect(request.url?.absoluteString == "https://uji.supabase.co/auth/v1/token?grant_type=refresh_token")
        #expect(request.json as? [String: String] == ["refresh_token": "r1"])
        #expect(request.bearer == nil)
    }

    @Test(arguments: [400, 401, 403], [
        #"{"code":400,"error_code":"refresh_token_not_found","msg":"Invalid Refresh Token: Refresh Token Not Found"}"#,
        // Bentuk OAuth, yang masih dipakai Auth untuk sebagian penolakan.
        #"{"error":"invalid_grant","error_description":"Invalid Refresh Token: Refresh Token Not Found"}"#,
    ])
    func aRejectedRefreshEndsTheSession(status: Int, body: String) async throws {
        let server = Server(issued: 1) { _ in (status, body) }
        let sessions = MemorySessions("r1"), client = makeClient(server, sessions)
        await #expect(throws: CloudError.signedOut) { try await client.resume() }
        #expect(await sessions.token == nil)
        #expect(try await client.resume() == nil)
        #expect(await server.requests.count == 1)
    }

    @Test(arguments: [400, 401, 403], [
        "", "{}", "<html>403 Forbidden</html>",
        #"{"message":"Invalid API key","hint":"Double check your Supabase `anon` or `service_role` API key."}"#,
        #"{"error":"Forbidden"}"#, #"{"error_code":1020,"msg":"Access denied"}"#, #"{"code":400,"error_code":"","msg":"Bad Request"}"#,
    ])
    func aRefusalNotFromAuthKeepsTheSession(status: Int, body: String) async throws {
        let server = Server(issued: 1) { _ in (status, body) }, sessions = MemorySessions("r1")
        let client = makeClient(server, sessions)
        await #expect(throws: CloudError.busy) { try await client.resume() }
        #expect(await sessions.token == "r1")

        await server.reply { _ in nil }
        #expect(try await client.resume() == owner)
    }

    @Test(arguments: [408, 429, 500, 502, 503])
    func aBusyServerKeepsTheSession(status: Int) async {
        let server = Server(issued: 1) { _ in (status, "") }, sessions = MemorySessions("r1")
        await #expect(throws: CloudError.busy) { try await makeClient(server, sessions).resume() }
        #expect(await sessions.token == "r1")
    }

    @Test(arguments: [URLError.Code.notConnectedToInternet, .timedOut, .cannotFindHost, .secureConnectionFailed, .cancelled])
    func aLostConnectionKeepsTheSession(code: URLError.Code) async throws {
        let server = Server(issued: 1) { _ in throw URLError(code) }, sessions = MemorySessions("r1")
        let client = makeClient(server, sessions)
        await #expect(throws: CloudError.offline) { try await client.resume() }
        #expect(await sessions.token == "r1")

        // Setelah internet kembali, permintaan data langsung memakai sesi yang tersimpan.
        await server.reply { _ in nil }
        try await client.upsert([project()])
        #expect(await sessions.token == "r2")
    }

    // MARK: - Perpanjangan

    @Test(arguments: [(59, 1), (120, 0)])
    func theTokenIsRenewedAMinuteEarly(lifetime: Int, refreshes: Int) async throws {
        let server = Server(lifetimes: [lifetime]), client = try await signedIn(server)
        try await client.upsert([project()])
        #expect(await server.refreshes == refreshes)
        #expect(await server.writes.map(\.bearer) == ["Bearer a\(1 + refreshes)"])
    }

    @Test func concurrentRequestsShareOneRefresh() async throws {
        let server = Server(lifetimes: [0]), gate = Gate(), client = try await signedIn(server)
        await server.reply { request in
            if request.isRefresh { await gate.pass() }
            return nil
        }
        try await withThrowingTaskGroup(of: Void.self) { group in
            for _ in 0..<5 { group.addTask { try await client.upsert([project()]) } }
            await gate.arrived()
            try await Task.sleep(for: .milliseconds(50))
            await gate.open()
            try await group.waitForAll()
        }
        #expect(await server.refreshes == 1)
        #expect(await server.writes.map(\.bearer) == Array(repeating: "Bearer a2", count: 5))
    }

    @Test func requestsRejectedTogetherShareOneRefresh() async throws {
        let server = Server(), client = try await signedIn(server)
        // Token akses dianggap habis oleh server, padahal menurut jam Mac masih berlaku.
        await server.reply { request in
            request.bearer == "Bearer a1" ? (401, #"{"message":"JWT expired"}"#) : nil
        }
        try await withThrowingTaskGroup(of: Void.self) { group in
            for _ in 0..<5 { group.addTask { try await client.upsert([project()]) } }
            try await group.waitForAll()
        }
        #expect(await server.refreshes == 1)
    }

    @Test func theNewRefreshTokenIsStoredBeforeAnyData() async throws {
        let events = Events(), gate = Gate()
        let server = Server(lifetimes: [0], events: events)
        let sessions = MemorySessions(events: events) { if $0 == "r2" { await gate.pass() } }
        let client = try await signedIn(server, sessions)

        let first = Task { try await client.upsert([project()]) }
        await gate.arrived()
        // Datang saat token baru sudah diterima tetapi belum tersimpan.
        let second = Task { try await client.upsert([project()]) }
        try await Task.sleep(for: .milliseconds(50))
        #expect(await server.writes.isEmpty)
        await gate.open()
        try await first.value
        try await second.value
        #expect(events.all == ["POST /auth/v1/token", "simpan r1", "POST /auth/v1/token", "simpan r2",
                               "POST /rest/v1/projects", "POST /rest/v1/projects"])
    }

    @Test func cancellingOneRequestKeepsTheSharedRefresh() async throws {
        let server = Server(lifetimes: [0]), gate = Gate(), sessions = MemorySessions()
        let client = try await signedIn(server, sessions)
        await server.reply { request in
            if request.isRefresh {
                await gate.pass()
                try Task.checkCancellation()
            }
            return nil
        }
        let first = Task { try await client.upsert([project()]) }
        await gate.arrived()
        first.cancel()
        await gate.open()
        _ = await first.result
        #expect(await sessions.token == "r2")
    }

    // MARK: - Keluar dan ganti akun

    @Test func signOutEndsTheServerSession() async throws {
        let server = Server(), sessions = MemorySessions(), client = try await signedIn(server, sessions)
        await client.signOut()
        #expect(await sessions.token == nil)
        let request = try #require(await server.requests.last)
        #expect(request.httpMethod == "POST")
        #expect(request.url?.absoluteString == "https://uji.supabase.co/auth/v1/logout?scope=local")
        #expect(request.bearer == "Bearer a1")
        await #expect(throws: CloudError.signedOut) { try await client.upsert([project()]) }
        #expect(try await client.resume() == nil)
        #expect(await server.writes.isEmpty)
    }

    @Test func signOutWorksOfflineAndWithoutASession() async throws {
        let server = Server(), sessions = MemorySessions(), client = try await signedIn(server, sessions)
        await server.reply { _ in throw URLError(.notConnectedToInternet) }
        await client.signOut()
        #expect(await sessions.token == nil)
        await #expect(throws: CloudError.signedOut) { try await client.upsert([project()]) }

        let stored = MemorySessions("r1"), other = Server()
        await makeClient(other, stored).signOut()
        #expect(await stored.token == nil)
        #expect(await other.requests.isEmpty)
    }

    @Test func signOutDuringARefreshStaysSignedOut() async throws {
        let server = Server(lifetimes: [0]), gate = Gate(), sessions = MemorySessions()
        let client = try await signedIn(server, sessions)
        await server.reply { request in
            if request.isRefresh { await gate.pass() }
            return nil
        }
        let upload = Task { try await client.upsert([project()]) }
        await gate.arrived()
        await client.signOut()
        await gate.open()
        await #expect(throws: CloudError.signedOut) { try await upload.value }
        #expect(await sessions.token == nil)
        #expect(try await client.resume() == nil)
        #expect(await server.writes.isEmpty)
    }

    @Test func signOutWhileTheNewTokenIsBeingStoredDeletesIt() async throws {
        let server = Server(lifetimes: [0]), gate = Gate()
        let sessions = MemorySessions { if $0 == "r2" { await gate.pass() } }
        let client = try await signedIn(server, sessions)
        let upload = Task { try await client.upsert([project()]) }
        await gate.arrived()
        let leaving = Task { await client.signOut() }
        try await Task.sleep(for: .milliseconds(50))
        await gate.open()
        await leaving.value
        _ = await upload.result
        #expect(await sessions.token == nil)
    }

    @Test(arguments: [nil, 400])
    func aNewSignInIsNotReplacedByAnOldRefresh(refreshStatus: Int?) async throws {
        let server = Server(lifetimes: [0]), gate = Gate(), sessions = MemorySessions()
        let client = try await signedIn(server, sessions)
        await server.reply { request in
            guard request.isRefresh else { return nil }
            await gate.pass()
            if let refreshStatus {
                return (refreshStatus, #"{"code":400,"error_code":"refresh_token_already_used","msg":"Invalid Refresh Token: Already Used"}"#)
            }
            return (200, """
                {"access_token":"lama","expires_in":3600,"refresh_token":"lama","user":{"id":"\(UUID())","email":"lama@example.com"}}
                """)
        }
        let upload = Task { try await client.upsert([project()]) }
        await gate.arrived()
        _ = try await client.signIn(email: owner.email, password: password)
        await gate.open()
        // Data yang disiapkan untuk akun lama tidak dikirim ke akun baru.
        await #expect(throws: CloudError.busy) { try await upload.value }
        #expect(await server.writes.isEmpty)
        #expect(await sessions.token == "r2")
        try await client.upsert([project()])
        #expect(await server.writes.map(\.bearer) == ["Bearer a2"])
    }

    @Test func signOutDuringASignInWins() async throws {
        let gate = Gate(), sessions = MemorySessions()
        let server = Server { _ in
            await gate.pass()
            return nil
        }
        let client = makeClient(server, sessions)
        let entering = Task { try await client.signIn(email: owner.email, password: password) }
        await gate.arrived()
        await client.signOut()
        await gate.open()
        await #expect(throws: CloudError.signedOut) { try await entering.value }
        #expect(await sessions.token == nil)
    }

    @Test func signOutWhileASignInIsBeingStoredWins() async throws {
        let gate = Gate(), sessions = MemorySessions { _ in await gate.pass() }
        let client = makeClient(Server(), sessions)
        let entering = Task { try await client.signIn(email: owner.email, password: password) }
        await gate.arrived()
        let before = await client.epoch
        let leaving = Task { await client.signOut() }
        while await client.epoch == before { await Task.yield() }
        await gate.open()
        await #expect(throws: CloudError.signedOut) { try await entering.value }
        await leaving.value
        #expect(await sessions.token == nil)
    }

    @Test func aNewSignInDuringASecondRejectionIsNotReportedAsSignedOut() async throws {
        let server = Server(), gate = Gate(), sessions = MemorySessions(deleting: { await gate.pass() })
        let client = try await signedIn(server, sessions)
        await server.reply { $0.url!.path.hasPrefix("/rest/") ? (401, #"{"message":"JWT invalid"}"#) : nil }
        let upload = Task { try await client.upsert([project()]) }
        await gate.arrived()
        let before = await client.epoch
        let entering = Task { try await client.signIn(email: owner.email, password: password) }
        while await client.epoch == before { await Task.yield() }
        await gate.open()
        await #expect(throws: CloudError.busy) { try await upload.value }
        #expect(try await entering.value == owner)
        #expect(await sessions.token == "r3")
    }

    // MARK: - Data API

    @Test func upsertSendsWholeRowsPerTable() async throws {
        let server = Server(), client = try await signedIn(server)
        let job = UUID()
        func question(_ stage: String) -> CloudRow {
            CloudRow(table: .questions, jobID: job, values: [
                "job_id": .text(job.uuidString), "stage_id": .text(stage), "items": .json(["a\0b"]),
            ])
        }
        try await client.upsert([question("grill"), project("ka\0sir"), question("spec")])

        let writes = await server.writes
        #expect(writes.map { $0.url!.absoluteString } == [
            "https://uji.supabase.co/rest/v1/projects?on_conflict=user_id%2Cid",
            "https://uji.supabase.co/rest/v1/questions?on_conflict=user_id%2Cjob_id%2Cstage_id",
        ])
        #expect(writes.allSatisfy {
            $0.httpMethod == "POST" && $0.bearer == "Bearer a1" && $0.timeoutInterval == 30
                && $0.value(forHTTPHeaderField: "apikey") == "sb_publishable_uji"
                && $0.value(forHTTPHeaderField: "Prefer") == "resolution=merge-duplicates,return=minimal"
        })
        #expect(writes.map { String(decoding: $0.httpBody!, as: UTF8.self) } == [
            #"[{"deleted_at":null,"id":"P1","name":"kasir","position":0}]"#,
            #"[{"deleted_at":null,"items":["ab"],"job_id":"\#(job)","stage_id":"grill"},"#
                + #"{"deleted_at":null,"items":["ab"],"job_id":"\#(job)","stage_id":"spec"}]"#,
        ])
    }

    @Test func nothingIsSentForNoRows() async throws {
        let server = Server(), client = makeClient(server)
        try await client.upsert([])
        try await client.markDeleted([], in: .jobs)
        #expect(await server.requests.isEmpty)
    }

    @Test func markDeletedFiltersByTheWholeKey() async throws {
        let server = Server(), client = try await signedIn(server), before = Date.now
        try await client.markDeleted([uploaded(.documents, "J1", "spec", "final"), uploaded(.documents, "J1", "grill", "draft")], in: .documents)
        try await client.markDeleted([uploaded(.jobs, "J1")], in: .jobs)

        let writes = await server.writes
        #expect(writes.map(\.httpMethod) == ["PATCH", "PATCH"])
        #expect(writes.map { $0.url!.path } == ["/rest/v1/documents", "/rest/v1/jobs"])
        #expect(writes.map { $0.filter("or") } == [
            #"(and(job_id.eq."J1",stage_id.eq."spec",kind.eq."final"),and(job_id.eq."J1",stage_id.eq."grill",kind.eq."draft"))"#,
            #"(id.eq."J1")"#,
        ])
        #expect(writes.allSatisfy { $0.value(forHTTPHeaderField: "Prefer") == "return=minimal" })
        let body = writes[0].json
        #expect(Array(body.keys) == ["deleted_at"])
        let stamp = try #require(body["deleted_at"] as? String)
        #expect(stamp.hasSuffix("Z"))
        let date = try Date(stamp, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true))
        #expect(abs(date.timeIntervalSince(before)) < 60)
    }

    @Test func filterValuesAreQuotedAndEncoded() async throws {
        let server = Server(), client = try await signedIn(server)
        try await client.markDeleted([uploaded(.attention, #"a,b"c(d)\e f+g&h=i%j#k/é"#)], in: .attention)
        let url = try #require(await server.writes.first?.url?.absoluteString)
        #expect(url == "https://uji.supabase.co/rest/v1/attention?or=%28id.eq.%22"
                + "a%2Cb%5C%22c%28d%29%5C%5Ce%20f%2Bg%26h%3Di%25j%23k%2F%C3%A9%22%29")
    }

    @Test func manyDeletedRowsAreSplitIntoShortRequests() async throws {
        let server = Server(), client = try await signedIn(server)
        let ids = (0..<300).map { "tahap, \($0)" }
        try await client.markDeleted(ids.map { uploaded(.questions, UUID().uuidString, $0) }, in: .questions)
        let writes = await server.writes
        #expect(writes.count > 1)
        #expect(writes.allSatisfy { $0.url!.absoluteString.utf8.count < 5000 })
        let filters = writes.compactMap { $0.filter("or") }.joined()
        #expect(ids.allSatisfy { filters.contains("stage_id.eq.\"\($0)\"") })
        #expect(filters.components(separatedBy: "and(").count - 1 == ids.count)
    }

    @Test func anUnreadableKeyNeverBecomesABroadFilter() async throws {
        let server = Server(), client = try await signedIn(server)
        for key in ["[]", "rusak", #"["J1"]"#, #"["J1",null]"#] {
            let row = UploadedRow(table: "questions", key: key, jobID: "", hash: "")
            await #expect(throws: CloudError.rejected("Kunci baris questions tidak terbaca")) {
                try await client.markDeleted([row], in: .questions)
            }
        }
        #expect(await server.writes.isEmpty)
    }

    @Test func markAllDeletedSkipsTheGivenJobs() async throws {
        let server = Server(), client = try await signedIn(server)
        let job = UUID()
        try await client.markAllDeleted(in: .jobs, except: [job])
        try await client.markAllDeleted(in: .messages, except: [job])
        try await client.markAllDeleted(in: .projects, except: [job])
        try await client.markAllDeleted(in: .messages, except: [])

        let writes = await server.writes
        #expect(writes.allSatisfy { $0.httpMethod == "PATCH" && $0.filter("deleted_at") == "is.null" })
        #expect(writes.map { $0.filter("id") } == ["not.in.(\(job))", nil, nil, nil])
        #expect(writes.map { $0.filter("job_id") } == [nil, "not.in.(\(job))", nil, nil])
        #expect(writes.allSatisfy { Array($0.json.keys) == ["deleted_at"] })
    }

    @Test func anExpiredTokenIsRenewedOnceAndRetried() async throws {
        let server = Server(), sessions = MemorySessions(), client = try await signedIn(server, sessions)
        await server.reply { $0.bearer == "Bearer a1" ? (401, #"{"message":"JWT expired"}"#) : nil }
        try await client.upsert([project()])
        #expect(await server.writes.map(\.bearer) == ["Bearer a1", "Bearer a2"])
        #expect(await sessions.token == "r2")
    }

    @Test func aSecondRejectionSignsOut() async throws {
        let server = Server(), sessions = MemorySessions(), client = try await signedIn(server, sessions)
        await server.reply { $0.isRefresh ? nil : (401, #"{"message":"JWT invalid"}"#) }
        await #expect(throws: CloudError.signedOut) { try await client.upsert([project()]) }
        #expect(await server.writes.count == 2)
        #expect(await server.refreshes == 1)
        #expect(await sessions.token == nil)
    }

    @Test(arguments: [
        (400, #"{"code":"22P02","message":"invalid input syntax","details":"baris rahasia"}"#, CloudError.rejected("invalid input syntax")),
        (403, #"{"code":"42501","message":"permission denied for table jobs"}"#, .rejected("permission denied for table jobs")),
        (404, "", .rejected("HTTP 404")),
        (408, "", .busy), (429, "", .busy), (500, "", .busy), (504, "<html>", .busy),
    ])
    func dataFailuresKeepTheSession(status: Int, body: String, expected: CloudError) async throws {
        let server = Server(), sessions = MemorySessions(), client = try await signedIn(server, sessions)
        await server.reply { _ in (status, body) }
        await #expect(throws: expected) { try await client.upsert([project()]) }
        #expect(await server.writes.count == 1)
        #expect(await sessions.token == "r1")
    }

    @Test func dataWithoutInternetIsOffline() async throws {
        let server = Server(), sessions = MemorySessions(), client = try await signedIn(server, sessions)
        await server.reply { _ in throw URLError(.networkConnectionLost) }
        await #expect(throws: CloudError.offline) { try await client.upsert([project()]) }
        #expect(await sessions.token == "r1")
    }

    // MARK: - Jaringan

    @Test func redirectsAreRefused() async throws {
        let from = URL(string: "https://uji.supabase.co")!, to = URL(string: "https://contoh.com")!
        let session = URLSession(configuration: .ephemeral)
        defer { session.invalidateAndCancel() }
        // Task ini tidak pernah dijalankan, jadi tidak membuka jaringan.
        let next = await NoRedirect().urlSession(
            session, task: session.dataTask(with: from),
            willPerformHTTPRedirection: HTTPURLResponse(url: from, statusCode: 307, httpVersion: nil, headerFields: nil)!,
            newRequest: URLRequest(url: to))
        #expect(next == nil)
    }
}
