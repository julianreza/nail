import Foundation
import SQLite3
import Synchronization
import Testing
@testable import NailCloud
@testable import NailCore
@testable import NailStore

private let kasir = ProjectFolder(name: "kasir", path: "/kasir"), toko = ProjectFolder(name: "toko", path: "/toko")
private let address = URL(string: "https://uji.supabase.co")!
private let ani = "ani@example.com", budi = "budi@example.com"
private let userIDs = [ani: UUID(uuidString: "6F0C7C0E-0000-4000-8000-000000000001")!,
                       budi: UUID(uuidString: "6F0C7C0E-0000-4000-8000-000000000002")!]
/// Jamnya dibuang dari laporan supaya bisa dibandingkan.
private let done = CloudStatus.upToDate(.distantPast)

private func message(_ text: String) -> ChatMessage { ChatMessage(fromOwner: true, text: text) }

private func savedJob(_ messages: [ChatMessage], folder: String = kasir.path) -> SavedJob {
    var job = Job(project: "kasir", title: "Catat penjualan", request: "Catat", workflow: Workflow.builtIns[0], folder: folder)
    _ = job.apply(.start)
    return SavedJob(job: job, createdAt: .now, savedAt: .now, chats: ["brainstorm": messages], drafts: ["brainstorm": "Draf"],
                    questions: [:], designComments: [:], ticketComments: [], documentComments: [:], sessions: [:],
                    records: [], files: DocumentFiles(), active: [])
}

// MARK: - Tiruan

/// `pause` yang baru selesai kalau tes meloloskannya. Paling banyak ada satu yang menunggu.
private final class Pauses: Sendable {
    private struct Waiter {
        let id: UUID
        let continuation: CheckedContinuation<Void, any Error>
    }

    private let waiting = Mutex<Waiter?>(nil)
    private let started = AsyncStream.makeStream(of: Duration.self), ended = AsyncStream.makeStream(of: Void.self)

    var isWaiting: Bool { waiting.withLock { $0 != nil } }

    func pause(_ duration: Duration) async throws {
        let id = UUID()
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { begin(Waiter(id: id, continuation: $0), duration) }
        } onCancel: {
            cancel(id)
        }
    }

    private func begin(_ waiter: Waiter, _ duration: Duration) {
        waiting.withLock { waiting in
            // Di dalam kunci, supaya pembatalan tidak terselip di antaranya.
            if Task.isCancelled { return waiter.continuation.resume(throwing: CancellationError()) }
            if waiting != nil { Issue.record("Dua jeda berjalan bersamaan") }
            waiting = waiter
            started.continuation.yield(duration)
        }
    }

    private func cancel(_ id: UUID) {
        waiting.withLock { waiting in
            guard let waiter = waiting, waiter.id == id else { return }
            waiter.continuation.resume(throwing: CancellationError())
            waiting = nil
            ended.continuation.yield()
        }
    }

    /// Lama jeda berikutnya, setelah jeda itu benar-benar dimulai.
    func next() async -> Duration? {
        var iterator = started.stream.makeAsyncIterator()
        return await iterator.next()
    }

    /// Menunggu satu jeda dibatalkan.
    func cancelled() async { for await _ in ended.stream { break } }

    func pass() {
        waiting.withLock { waiting in
            if waiting == nil { Issue.record("Tidak ada jeda yang berjalan") }
            waiting?.continuation.resume()
            waiting = nil
        }
    }
}

private final class Reports: Sendable {
    private let list = Mutex<[(status: CloudStatus, user: CloudUser?)]>([])
    private let stream = AsyncStream.makeStream(of: CloudStatus.self)

    var all: [CloudStatus] { list.withLock { $0.map(\.status) } }
    var user: CloudUser? { list.withLock { $0.last?.user } }

    func add(_ status: CloudStatus, _ user: CloudUser?) {
        let status = if case .upToDate = status { done } else { status }
        list.withLock { $0.append((status, user)) }
        stream.continuation.yield(status)
    }

    func next() async -> CloudStatus? {
        var iterator = stream.stream.makeAsyncIterator()
        return await iterator.next()
    }
}

/// Menahan satu permintaan sampai dibuka tes, juga kalau pengirimnya sudah dibatalkan.
private final class Gate: Sendable {
    private let arrival = AsyncStream.makeStream(of: Void.self), opening = AsyncStream.makeStream(of: Void.self)

    func pass() async {
        arrival.continuation.yield()
        await Task { [opening] in for await _ in opening.stream { break } }.value
    }

    func arrived() async { for await _ in arrival.stream { break } }
    func open() { opening.continuation.yield() }
}

private actor MemorySessions: SessionStore {
    private var token: String?
    private let works: Bool
    private let saving: @Sendable (String) async -> Void
    init(works: Bool = true, saving: @escaping @Sendable (String) async -> Void = { _ in }) {
        self.works = works
        self.saving = saving
    }
    func read() -> String? { token }
    func save(_ refreshToken: String) async -> Bool {
        await saving(refreshToken)
        if works { token = refreshToken }
        return works
    }
    func delete() { token = nil }
}

/// Seperti URLSession: pembatalan langsung mengakhiri permintaan, tetapi server tetap memprosesnya.
private final class Connection: Sendable {
    private let count = Mutex(0)
    var cancellations: Int { count.withLock { $0 } }

    func send(_ request: URLRequest, to server: Server) async throws -> (Data, Int) {
        let answers = AsyncThrowingStream<(Data, Int), any Error> { continuation in
            continuation.onTermination = { reason in
                if case .cancelled = reason { self.count.withLock { $0 += 1 } }
            }
            Task {
                do {
                    continuation.yield(try await server.answer(request))
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
        }
        var answer: (Data, Int)?
        for try await value in answers { answer = value }
        guard let answer else { throw URLError(.cancelled) }
        return answer
    }
}

private enum Edit: Sendable, CaseIterable {
    case add, change, delete
}

private enum Trouble: Sendable, CaseIterable {
    case offline, busy, lostAnswer
}

/// Auth dan Data API yang menyimpan barisnya di memori, terpisah per pengguna.
private actor Server {
    struct Stored: Equatable {
        var values: String
        var isDeleted = false
    }
    /// `held` menyimpan barisnya, lalu menahan jawabannya.
    enum Reply: Sendable { case normal, trouble(Trouble), answer(Int, String), held(Gate) }
    typealias Rule = @Sendable (URLRequest, Int) async -> Reply

    private(set) var stored: [String: [String: Stored]] = [:]
    /// Hanya permintaan data, tanpa login.
    private(set) var writes: [URLRequest] = []
    private(set) var logins = 0
    /// Permintaan data terbanyak yang berjalan bersamaan.
    private(set) var mostAtOnce = 0
    private var current = 0
    private var rule: Rule = { _, _ in .normal }

    func set(_ rule: @escaping Rule) { self.rule = rule }
    func work() { rule = { _, _ in .normal } }
    func empty() { stored = [:] }
    func add(_ table: CloudTable, _ id: String, for email: String) {
        stored[email, default: [:]]["\(table.rawValue)[\"\(id)\"]"] = Stored(values: "")
    }

    /// Baris yang tidak ditandai terhapus.
    func live(_ email: String = ani) -> [String: String] {
        (stored[email] ?? [:]).filter { !$0.value.isDeleted }.mapValues(\.values)
    }

    func deleted(_ email: String = ani) -> Set<String> { Set((stored[email] ?? [:]).filter(\.value.isDeleted).keys) }

    func answer(_ request: URLRequest) async throws -> (Data, Int) {
        let isData = request.url!.path.hasPrefix("/rest/")
        if isData {
            writes.append(request)
            current += 1
            mostAtOnce = max(mostAtOnce, current)
        } else {
            logins += 1
        }
        defer { if isData { current -= 1 } }
        switch await rule(request, writes.count) {
        case .normal: break
        case .trouble(.offline): throw URLError(.notConnectedToInternet)
        case .trouble(.busy): return (Data(), 503)
        case .trouble(.lostAnswer):
            _ = try handle(request)
            throw URLError(.networkConnectionLost)
        case .answer(let status, let body): return (Data(body.utf8), status)
        case .held(let gate):
            let answer = try handle(request)
            await gate.pass()
            return answer
        }
        return try handle(request)
    }

    private func handle(_ request: URLRequest) throws -> (Data, Int) {
        let path = request.url!.path
        if path == "/auth/v1/logout" { return (Data(), 204) }
        let body = try JSONSerialization.jsonObject(with: request.httpBody!)
        if path == "/auth/v1/token" {
            let body = body as! [String: String]
            let email = body["email"] ?? String(body["refresh_token"]!.dropFirst(2))
            if let password = body["password"], password != "benar" {
                return (Data(#"{"error_code":"invalid_credentials"}"#.utf8), 400)
            }
            return (Data("""
                {"access_token":"a-\(email)","expires_in":3600,"refresh_token":"r-\(email)",
                 "user":{"id":"\(userIDs[email]!)","email":"\(email)"}}
                """.utf8), 200)
        }
        let email = String(request.value(forHTTPHeaderField: "Authorization")!.dropFirst("Bearer a-".count))
        let table = CloudTable(rawValue: request.url!.lastPathComponent)!
        var rows = stored[email] ?? [:]
        if request.httpMethod == "POST" {
            for var row in body as! [[String: Any]] {
                #expect(row.removeValue(forKey: "deleted_at") is NSNull)
                if table != .jobs, let job = row["job_id"], rows["jobs[\"\(job)\"]"] == nil {
                    return (Data(#"{"message":"job belum ada"}"#.utf8), 409)
                }
                let key = try canonical(table.keyColumns.map { row[$0]! })
                rows[table.rawValue + key] = Stored(values: try canonical(row))
            }
        } else {
            let query = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)!.queryItems!
            for (key, row) in rows where key.hasPrefix(table.rawValue + "[") && !row.isDeleted {
                let values = try JSONDecoder().decode([String].self, from: Data(key.dropFirst(table.rawValue.count).utf8))
                let terms = zip(table.keyColumns, values).map { "\($0).eq.\"\($1)\"" }.joined(separator: ",")
                let matches = query.allSatisfy { item in
                    switch item.name {
                    case "or": item.value!.contains(terms)
                    case "deleted_at": true
                    // `not.in` atas id pekerjaan, yang selalu menjadi kunci pertama di tabel yang dites.
                    default: !item.value!.contains(values[0])
                    }
                }
                if matches { rows[key]!.isDeleted = true }
            }
        }
        stored[email] = rows
        return (Data(), 204)
    }
}

private func canonical(_ value: Any) throws -> String {
    String(decoding: try JSONSerialization.data(withJSONObject: value, options: [.sortedKeys, .withoutEscapingSlashes]), as: UTF8.self)
}

private extension URLRequest {
    var table: CloudTable? { CloudTable(rawValue: url!.lastPathComponent) }
    var isUpsert: Bool { httpMethod == "POST" }
    var rowCount: Int { (try? JSONSerialization.jsonObject(with: httpBody!) as? [Any])?.count ?? 0 }
}

private extension CloudSync {
    /// Selesai setelah jeda yang diloloskan dan putaran sesudahnya selesai.
    func settle() async {
        await waiting?.value
        await round?.value
    }
}

/// Satu Mac dengan database sementara dan server tiruannya.
private final class Mac {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("nail-tes-\(UUID().uuidString)")
    let database: NailDatabase
    let server = Server(), connection = Connection(), pauses = Pauses(), reports = Reports()
    let sessions: MemorySessions
    var workflows = [Workflow.builtIns[0]]
    private(set) var sync: CloudSync!

    init(jobs: [SavedJob] = [], sessions: MemorySessions = MemorySessions()) throws {
        self.sessions = sessions
        database = try NailDatabase(directory: folder)
        try database.save([kasir, toko])
        for job in jobs { try database.save(job) }
        open()
    }

    deinit { try? FileManager.default.removeItem(at: folder) }

    /// Seperti membuka Nail lagi: hanya database dan Keychain yang bertahan.
    func open(project: URL = address) {
        let client = CloudClient(config: CloudConfig(url: project.absoluteString, key: "sb_publishable_uji")!, sessions: sessions,
                                 transport: { [server, connection] in try await connection.send($0, to: server) })
        sync = CloudSync(database: database, client: client, project: project, workflows: workflows,
                         pause: { [pauses] in try await pauses.pause($0) }, report: { [reports] in reports.add($0, $1) })
    }

    func close() { sync = nil }

    func signIn(_ email: String = ani) async throws { try await sync.signIn(email: email, password: "benar") }

    /// Login lalu menunggu semuanya terkirim.
    func signInAndUpload() async throws {
        try await signIn()
        #expect(await reports.next() == .uploading)
        #expect(await reports.next() == done)
    }

    func changed(workflows: [Workflow]? = nil) async {
        await sync.changed(workflows: workflows)
        #expect(await pauses.next() == .seconds(2))
        pauses.pass()
    }

    func rows() throws -> [CloudRow] { try cloudRows(database.cloudSource(), workflows: workflows) }

    func expected() throws -> [String: String] {
        Dictionary(uniqueKeysWithValues: try rows().map {
            ($0.table.rawValue + $0.key, try canonical(JSONSerialization.jsonObject(with: encoded($0.values))))
        })
    }

    func recorded(_ email: String = ani) throws -> Set<String>? {
        try database.uploaded(account: "\(address.absoluteString) \(userIDs[email]!.uuidString)").map { Set($0.map { $0.table + $0.key }) }
    }

    /// Server dan catatan unggahan sama dengan isi SQLite.
    func expectCopied(_ email: String = ani, sourceLocation: SourceLocation = #_sourceLocation) async throws {
        let expected = try expected()
        #expect(await server.live(email) == expected, sourceLocation: sourceLocation)
        #expect(try recorded(email) == Set(expected.keys), sourceLocation: sourceLocation)
    }

    /// Mengubah database di luar Nail, untuk merusaknya.
    func execute(_ sql: String) {
        var handle: OpaquePointer?
        #expect(sqlite3_open(folder.appendingPathComponent("nail.sqlite").path, &handle) == SQLITE_OK)
        #expect(sqlite3_exec(handle, sql, nil, nil, nil) == SQLITE_OK)
        sqlite3_close(handle)
    }
}

@Suite(.timeLimit(.minutes(1))) struct CloudSyncTests {
    // MARK: - Selisih

    @Test func theFirstRoundCopiesEverythingAndAQuietRoundSendsNothing() async throws {
        let mac = try Mac(jobs: [savedJob([message("Halo")])])
        try await mac.signInAndUpload()
        try await mac.expectCopied()
        #expect(mac.reports.user == CloudUser(id: userIDs[ani]!, email: ani))

        let sent = await mac.server.writes.count
        await mac.changed()
        #expect(await mac.reports.next() == done)
        #expect(await mac.server.writes.count == sent)
        #expect(mac.reports.all == [.uploading, done, done])
    }

    @Test func aNewMessageSendsOnlyItsRow() async throws {
        var job = savedJob([message("Halo")])
        let mac = try Mac(jobs: [job, savedJob([message("Lain")])])
        try await mac.signInAndUpload()
        let sent = await mac.server.writes.count
        job.chats["brainstorm"]?.append(message("Baru"))
        try mac.database.save(job)
        await mac.changed()
        #expect(await mac.reports.next() == .uploading)
        #expect(await mac.reports.next() == done)
        let new = await mac.server.writes.dropFirst(sent)
        #expect(new.map(\.table) == [.messages] && new.map(\.rowCount) == [1])
        try await mac.expectCopied()
    }

    @Test func aNewWorkflowListReplacesTheOldOne() async throws {
        let mac = try Mac()
        try await mac.signInAndUpload()
        mac.workflows = [Workflow.builtIns[1]]
        await mac.changed(workflows: mac.workflows)
        #expect(await mac.reports.next() == .uploading)
        #expect(await mac.reports.next() == done)
        try await mac.expectCopied()
        #expect(await mac.server.deleted() == ["workflows[\"\(Workflow.builtIns[0].id)\"]"])

        // Daftar itu tetap dipakai putaran berikutnya.
        await mac.changed()
        #expect(await mac.reports.next() == done)
        try await mac.expectCopied()
    }

    @Test func requestsStayWithinTheLimits() async throws {
        let many = savedJob((0..<450).map { message("\($0)") })
        let mac = try Mac(jobs: [many])
        try await mac.signInAndUpload()
        #expect(await mac.server.writes.filter { $0.isUpsert && $0.table == .messages }.map(\.rowCount) == [200, 200, 50])

        let sent = await mac.server.writes.count
        let large = String(repeating: "x", count: 400_000)
        try mac.database.save(savedJob([message(large), message(large), message(large), message(large + large + large), message("a")]))
        await mac.changed()
        #expect(await mac.reports.next() == .uploading)
        #expect(await mac.reports.next() == done)
        let new = await mac.server.writes.dropFirst(sent).filter { $0.table == .messages }
        #expect(new.map(\.rowCount).reduce(0, +) == 5)
        #expect(new.allSatisfy { $0.httpBody!.count <= 1_000_000 || $0.rowCount == 1 })
        #expect(new.contains { $0.httpBody!.count > 1_000_000 } && new.contains { $0.rowCount > 1 })
        try await mac.expectCopied()
    }

    // MARK: - Gangguan

    /// Permintaan ke-n gagal, untuk setiap n di unggahan pertama dan sesudah perubahan.
    @Test(arguments: Trouble.allCases, [false, true])
    fileprivate func everyFailurePointRecovers(trouble: Trouble, reopens: Bool) async throws {
        var failing = 1
        while true {
            var job = savedJob([message("Satu"), message("Dua")])
            let mac = try Mac(jobs: [job])
            await mac.server.set { [failing] request, number in
                request.table != nil && number == failing ? .trouble(trouble) : .normal
            }

            func finish() async {
                while let status = await mac.reports.next(), status != done {
                    guard status != .uploading else { continue }
                    #expect(status == .waiting(trouble == .busy ? .busy : .offline))
                    #expect(await mac.pauses.next() == .seconds(5))
                    if reopens {
                        mac.close()
                        await mac.pauses.cancelled()
                        mac.open()
                        await mac.sync.start()
                    } else {
                        mac.pauses.pass()
                    }
                }
            }
            try await mac.signIn()
            await finish()
            try await mac.expectCopied()

            job.chats["brainstorm"]?.removeFirst()
            job.job.title = "Lain"
            try mac.database.save(job)
            try mac.database.save([kasir])
            await mac.changed()
            await finish()
            try await mac.expectCopied()
            #expect(await mac.server.deleted().count == 2)
            if await mac.server.writes.count < failing { break }
            failing += 1
        }
        #expect(failing > 15)
    }

    /// Server menyimpan perubahannya, tetapi jawabannya tidak pernah tercatat. Setelah itu SQLite kembali
    /// seperti semula, jadi selisihnya dengan catatan lama kosong.
    @Test(arguments: Edit.allCases, [false, true])
    fileprivate func aLostAnswerIsNotForgottenWhenTheChangeIsUndone(edit: Edit, quits: Bool) async throws {
        let original = savedJob([message("Satu"), message("Dua")]), gate = Gate()
        let mac = try Mac(jobs: [original])
        try await mac.signInAndUpload()
        let before = await mac.server.live()

        var job = original
        switch edit {
        case .add: job.chats["brainstorm"]?.append(message("Tiga"))
        case .change: job.chats["brainstorm"]?[0].text = "Lain"
        case .delete: job.chats["brainstorm"]?.removeLast()
        }
        try mac.database.save(job)
        await mac.server.set { _, _ in quits ? .held(gate) : .trouble(.lostAnswer) }
        await mac.changed()
        #expect(await mac.reports.next() == .uploading)
        if quits { await gate.arrived() } else { #expect(await mac.pauses.next() == .seconds(5)) }
        #expect(await mac.server.live() != before)

        try mac.database.save(original)
        await mac.server.work()
        if quits {
            // Jawaban untuk Nail yang lama tidak pernah datang.
            mac.open()
            await mac.sync.start()
        } else {
            #expect(await mac.reports.next() == .waiting(.offline))
            mac.pauses.pass()
        }
        #expect(await mac.reports.next() == .uploading)
        #expect(await mac.reports.next() == done)
        #expect(await mac.server.live() == before)
        try await mac.expectCopied()
    }

    @Test func waitsGrowAndStartOverAfterSuccess() async throws {
        let mac = try Mac(jobs: [savedJob([message("Halo")])])
        try await mac.signInAndUpload()
        await mac.server.set { _, _ in .trouble(.offline) }
        mac.open()
        await mac.sync.start()
        #expect(await mac.reports.next() == .waiting(.offline))
        #expect(mac.reports.user == nil)

        // Setiap percobaan ulang menunggu 5 detik, lalu sisanya: 5, 15, 60, 300, 300.
        for rest in [0, 10, 55, 295, 295] {
            #expect(await mac.pauses.next() == .seconds(5))
            mac.pauses.pass()
            if rest > 0 {
                #expect(await mac.pauses.next() == .seconds(rest))
                if rest == 295 { break }
                mac.pauses.pass()
            }
            #expect(await mac.reports.next() == .waiting(.offline))
        }
        await mac.server.work()
        mac.pauses.pass()
        #expect(await mac.reports.next() == done)
        #expect(mac.reports.user?.email == ani)

        await mac.server.set { _, _ in .trouble(.busy) }
        mac.workflows = Workflow.builtIns
        await mac.changed(workflows: mac.workflows)
        #expect(await mac.reports.next() == .uploading)
        #expect(await mac.reports.next() == .waiting(.busy))
        #expect(await mac.pauses.next() == .seconds(5))
        await mac.server.work()
        mac.pauses.pass()
        #expect(await mac.reports.next() == .uploading)
        #expect(await mac.reports.next() == done)
        try await mac.expectCopied()
    }

    @Test func aChangeShortensTheWaitButNotBelowFiveSeconds() async throws {
        let mac = try Mac()
        await mac.server.set { request, _ in request.url!.path.hasPrefix("/rest/") ? .trouble(.offline) : .normal }
        try await mac.signIn()
        // Berubah di lima detik pertama: jedanya tetap habis dulu, lalu langsung mencoba.
        #expect(await mac.pauses.next() == .seconds(5))
        await mac.sync.changed()
        #expect(mac.pauses.isWaiting)
        #expect(await mac.server.writes.count == 1)
        mac.pauses.pass()

        // Tanpa perubahan baru, percobaan kedua menunggu 15 detik.
        #expect(await mac.pauses.next() == .seconds(5))
        #expect(await mac.server.writes.count == 2)
        mac.pauses.pass()
        #expect(await mac.pauses.next() == .seconds(10))
        await mac.server.work()
        await mac.changed()
        await mac.sync.settle()
        #expect(mac.reports.all.last == done)
        try await mac.expectCopied()
    }

    /// Perubahan yang belum terkirim tidak boleh membuat Nail mencoba setiap 5 detik selamanya.
    @Test func aChangeWhileTheSessionCannotOpenStillBacksOff() async throws {
        let mac = try Mac()
        try await mac.signInAndUpload()
        await mac.server.set { _, _ in .trouble(.offline) }
        mac.open()
        await mac.sync.start()
        #expect(await mac.pauses.next() == .seconds(5))
        await mac.sync.changed()
        mac.pauses.pass()
        #expect(await mac.pauses.next() == .seconds(5))
        mac.pauses.pass()
        #expect(await mac.pauses.next() == .seconds(10))
    }

    @Test func changesInARowShareOneRound() async throws {
        let mac = try Mac()
        try await mac.signInAndUpload()
        await mac.sync.changed()
        #expect(await mac.pauses.next() == .seconds(2))
        for _ in 0..<3 { await mac.sync.changed() }
        mac.pauses.pass()
        await mac.sync.settle()
        #expect(mac.reports.all == [.uploading, done, done])
        #expect(!mac.pauses.isWaiting)
    }

    // MARK: - Perubahan selama putaran

    @Test func aJobChangedWhileBeingSentEndsUpCurrent() async throws {
        var job = savedJob([message("Halo")])
        let mac = try Mac(jobs: [job]), gate = Gate()
        await mac.server.set { request, _ in
            if request.isUpsert, request.table == .messages { await gate.pass() }
            return .normal
        }
        try await mac.signIn()
        await gate.arrived()
        job.job.title = "Judul baru"
        job.chats["brainstorm"]?[0].text = "Terbaru"
        try mac.database.save(job)
        await mac.sync.changed()
        #expect(try await mac.server.live() != mac.expected())
        await mac.server.work()
        gate.open()
        // Digabung dulu seperti perubahan lain; selesai baru dilaporkan setelah versi terbarunya terkirim.
        #expect(await mac.pauses.next() == .seconds(2))
        #expect(mac.reports.all == [.uploading])
        mac.pauses.pass()
        await mac.sync.settle()
        try await mac.expectCopied()
        #expect(mac.reports.all == [.uploading, done])
    }

    /// Server dikosongkan dan semuanya diunggah ulang saat permintaan ke-n masih berjalan.
    @Test func uploadingEverythingDuringARoundLosesNothing() async throws {
        var held = 1
        while true {
            let mac = try Mac(jobs: [savedJob([message("Halo")])]), gate = Gate()
            await mac.server.set { [held] request, number in
                if request.table != nil, number == held { await gate.pass() }
                return .normal
            }
            try await mac.signIn()
            if held > 9 + Set(try mac.rows().map(\.table)).count { break }
            await gate.arrived()
            await mac.server.empty()
            await mac.server.add(.projects, "SISA", for: ani)
            await mac.sync.uploadEverything()
            gate.open()
            await mac.sync.settle()
            #expect(mac.reports.all.last == done)
            try await mac.expectCopied()
            #expect(await mac.server.deleted() == [#"projects["SISA"]"#])
            #expect(await mac.server.mostAtOnce == 1)
            held += 1
        }
        #expect(held > 13)
    }

    // MARK: - Terhapus dan rusak

    @Test func missingRowsAreMarkedAfterTheChangesButDamagedJobsAreKept() async throws {
        var job = savedJob([message("Satu"), message("Dua")])
        let damaged = savedJob([message("Rusak")])
        let mac = try Mac(jobs: [job, damaged])
        try await mac.signInAndUpload()
        let before = try mac.expected(), sent = await mac.server.writes.count
        let damagedKeys = Set(before.keys.filter { $0.contains(damaged.job.id.uuidString) })
        #expect(damagedKeys.count >= 3)

        let gone = try #require(job.chats["brainstorm"]?.first)
        job.chats["brainstorm"]?.removeFirst()
        try mac.database.save(job)
        mac.execute("UPDATE job SET body = 'rusak' WHERE id = '\(damaged.job.id.uuidString)'")
        await mac.changed()
        #expect(await mac.reports.next() == .uploading)
        #expect(await mac.reports.next() == done)
        let goneKey = "messages[\"\(job.job.id.uuidString)\",\"\(gone.id.uuidString)\"]"
        #expect(await mac.server.deleted() == [goneKey])
        #expect(await mac.server.writes.dropFirst(sent).map(\.isUpsert) == [true, false])
        #expect(await Set(mac.server.live().keys) == Set(before.keys).subtracting([goneKey]))

        // Unggah ulang juga tidak menandainya.
        await mac.sync.uploadEverything()
        #expect(await mac.reports.next() == .uploading)
        #expect(await mac.reports.next() == done)
        #expect(await mac.server.deleted() == [goneKey])

        // Pekerjaan yang benar-benar dihapus tetap ditandai.
        mac.execute("PRAGMA foreign_keys = ON; DELETE FROM job WHERE id = '\(job.job.id.uuidString)'")
        await mac.changed()
        await mac.sync.settle()
        #expect(await Set(mac.server.live().keys.filter { $0.contains(job.job.id.uuidString) }).isEmpty)
        #expect(await damagedKeys.isSubset(of: Set(mac.server.live().keys)))
    }

    @Test func projectsAndWorkflowsAreKeptWhileDataIsUnreadable() async throws {
        let mac = try Mac(jobs: [savedJob([message("Halo")])])
        try await mac.signInAndUpload()
        let before = try mac.expected()
        mac.execute("UPDATE project SET name = x'ff' WHERE path = '\(toko.path)'")
        #expect(try mac.database.load().unreadable == 1)
        mac.workflows = []
        await mac.changed(workflows: [])
        #expect(await mac.reports.next() == done)
        #expect(await mac.server.live() == before)

        await mac.sync.uploadEverything()
        #expect(await mac.reports.next() == .uploading)
        #expect(await mac.reports.next() == done)
        #expect(await mac.server.live() == before)
        #expect(await mac.server.deleted().isEmpty)
    }

    /// Setelah datanya terbaca lagi, yang memang dihapus baru ditandai.
    @Test func aDeletedProjectIsMarkedOnceDataIsReadable() async throws {
        let mac = try Mac()
        try await mac.signInAndUpload()
        mac.execute("INSERT INTO workflowChanges (id, body) VALUES (1, 'rusak')")
        try mac.database.save([kasir])
        await mac.changed()
        #expect(await mac.reports.next() == done)
        #expect(await mac.server.deleted().isEmpty)
        mac.execute("DELETE FROM workflowChanges")
        await mac.changed()
        #expect(await mac.reports.next() == .uploading)
        #expect(await mac.reports.next() == done)
        #expect(await mac.server.deleted().count == 1)
        try await mac.expectCopied()
    }

    /// Yang dilewati saat data rusak tetap ditandai setelah datanya terbaca, walau catatannya sudah dikosongkan.
    @Test(arguments: [false, true])
    func skippedMarkingIsDoneOnceDataIsReadable(switchesAccount: Bool) async throws {
        let damaged = savedJob([message("Rusak")])
        let mac = try Mac(jobs: [savedJob([message("Halo")]), damaged]), email = switchesAccount ? budi : ani
        try await mac.signIn(email)
        await mac.sync.settle()
        let before = Set(try mac.expected().keys)
        if switchesAccount {
            try await mac.signIn(ani)
            await mac.sync.settle()
        }
        mac.execute("UPDATE job SET body = 'rusak' WHERE id = '\(damaged.job.id.uuidString)'")
        mac.execute("UPDATE project SET name = x'ff' WHERE path = '\(toko.path)'")
        if switchesAccount { try await mac.signIn(budi) } else { await mac.sync.uploadEverything() }
        await mac.sync.settle()
        #expect(await mac.server.deleted(email).isEmpty)

        mac.execute("PRAGMA foreign_keys = ON; DELETE FROM job WHERE id = '\(damaged.job.id.uuidString)'")
        mac.execute("DELETE FROM project WHERE path = '\(toko.path)'")
        await mac.changed()
        await mac.sync.settle()
        #expect(mac.reports.all.last == done)
        try await mac.expectCopied(email)
        #expect(try await mac.server.deleted(email) == before.subtracting(mac.expected().keys))

        // Hanya sekali.
        let sent = await mac.server.writes.count
        await mac.changed()
        await mac.sync.settle()
        #expect(await mac.server.writes.count == sent)
    }

    /// Penandaan susulan terputus, lalu datanya rusak lagi: yang telanjur ditandai harus aktif kembali.
    @Test func interruptedMarkingDoesNotHideRows() async throws {
        let mac = try Mac(jobs: [savedJob([message("Halo")])])
        mac.execute("INSERT INTO workflowChanges (id, body) VALUES (1, 'rusak')")
        try await mac.signInAndUpload()
        let before = try mac.expected()
        mac.execute("DELETE FROM workflowChanges")
        await mac.server.set { request, _ in request.table == .documents ? .trouble(.offline) : .normal }
        await mac.changed()
        #expect(await mac.reports.next() == .uploading)
        #expect(await mac.reports.next() == .waiting(.offline))
        #expect(await mac.pauses.next() == .seconds(5))
        #expect(await mac.server.live() != before)

        mac.execute("INSERT INTO workflowChanges (id, body) VALUES (1, 'rusak')")
        await mac.server.work()
        mac.pauses.pass()
        await mac.sync.settle()
        #expect(mac.reports.all.last == done)
        #expect(await mac.server.live() == before)
    }

    @Test func uploadingEverythingRestoresAnEmptiedServer() async throws {
        let mac = try Mac(jobs: [savedJob([message("Halo")])])
        try await mac.signInAndUpload()
        await mac.server.empty()
        await mac.server.add(.jobs, "SISA", for: ani)
        await mac.sync.uploadEverything()
        #expect(await mac.reports.next() == .uploading)
        #expect(await mac.reports.next() == done)
        try await mac.expectCopied()
        #expect(await mac.server.deleted() == [#"jobs["SISA"]"#])
    }

    // MARK: - Akun

    @Test func anotherAccountOrProjectGetsEverything() async throws {
        let mac = try Mac(jobs: [savedJob([message("Halo")])])
        try await mac.signInAndUpload()
        let first = await mac.server.live()
        try await mac.signIn(budi)
        #expect(await mac.reports.next() == .uploading)
        #expect(await mac.reports.next() == done)
        try await mac.expectCopied(budi)
        #expect(await mac.server.live() == first)
        #expect(mac.reports.user?.email == budi)

        await mac.server.empty()
        mac.open(project: URL(string: "https://lain.supabase.co")!)
        await mac.sync.start()
        #expect(await mac.reports.next() == .uploading)
        #expect(await mac.reports.next() == done)
        #expect(try await mac.server.live(budi) == mac.expected())
    }

    /// Kiriman akun lama yang masih berjalan tidak boleh tercatat untuk akun baru.
    @Test func anotherAccountDuringARoundGetsEverything() async throws {
        let mac = try Mac(jobs: [savedJob([message("Halo")])]), gate = Gate()
        await mac.server.set { request, _ in
            if request.isUpsertOfJobs { await gate.pass() }
            return .normal
        }
        try await mac.signIn()
        await gate.arrived()
        await mac.server.work()
        try await mac.signIn(budi)
        gate.open()
        await mac.sync.settle()
        #expect(mac.reports.all.last == done)
        try await mac.expectCopied(budi)
        #expect(try mac.recorded(ani) == nil)
    }

    /// Kiriman lama yang masih diproses server tidak dibatalkan, dan yang baru menunggunya. Kalau tidak,
    /// isinya bisa tiba belakangan dan menimpa yang baru.
    @Test func aNewRoundWaitsForTheRequestInFlight() async throws {
        var job = savedJob([message("Halo")])
        let mac = try Mac(jobs: [job]), gate = Gate()
        await mac.server.set { request, _ in
            if request.isUpsertOfJobs { await gate.pass() }
            return .normal
        }
        try await mac.signIn()
        await gate.arrived()
        await mac.server.work()
        job.job.title = "Judul baru"
        try mac.database.save(job)
        await mac.sync.signOut()
        try await mac.signIn()
        await mac.sync.uploadEverything()
        #expect(mac.connection.cancellations == 0)
        // Kesempatan bagi putaran baru untuk mendahului; seharusnya ia menunggu.
        for _ in 0..<2000 where await mac.server.mostAtOnce == 1 { await Task.yield() }
        gate.open()
        await mac.sync.settle()
        #expect(mac.reports.all == [.uploading, .signedOut(expired: false), .uploading, done])
        #expect(await mac.server.mostAtOnce == 1)
        try await mac.expectCopied()
    }

    /// Client sudah memakai akun baru, tetapi `signIn` masih menunggu Keychain.
    @Test func theOldRoundStopsOnceTheClientHasAnotherAccount() async throws {
        let sending = Gate(), saving = Gate()
        let mac = try Mac(jobs: [savedJob([message("Halo")])], sessions: MemorySessions { token in
            if token == "r-\(budi)" { await saving.pass() }
        })
        await mac.server.set { request, _ in
            if request.isUpsertOfJobs { await sending.pass() }
            return .normal
        }
        try await mac.signIn()
        await sending.arrived()
        await mac.server.work()
        let sync = mac.sync!, sent = await mac.server.writes.count
        let login = Task { try await sync.signIn(email: budi, password: "benar") }
        await saving.arrived()
        sending.open()
        // Lewat pintu, supaya putaran yang tidak berhenti kena batas waktu dan bukan menggantung.
        let over = Gate()
        Task {
            await sync.round?.value
            await over.pass()
        }
        await over.arrived()
        #expect(await mac.server.writes.count == sent)
        #expect(mac.reports.all == [.uploading])

        saving.open()
        try await login.value
        await sync.settle()
        #expect(mac.reports.all == [.uploading, .uploading, done])
        try await mac.expectCopied(budi)
    }

    /// Putaran barunya masih menunggu kiriman lama, tetapi pemilik sudah melihat bahwa ia masuk.
    @Test func signingInIsReportedWhileAnOldRequestHangs() async throws {
        let mac = try Mac(jobs: [savedJob([message("Halo")])]), gate = Gate()
        await mac.server.set { request, _ in
            if request.isUpsertOfJobs { await gate.pass() }
            return .normal
        }
        try await mac.signIn()
        await gate.arrived()
        await mac.server.work()
        await mac.sync.signOut()
        try await mac.signIn(budi)
        #expect(mac.reports.all == [.uploading, .signedOut(expired: false), .uploading])
        #expect(mac.reports.user?.email == budi)

        // Putarannya sendiri tidak mengulang laporan yang sama.
        gate.open()
        await mac.sync.settle()
        #expect(mac.reports.all == [.uploading, .signedOut(expired: false), .uploading, done])
        try await mac.expectCopied(budi)
    }

    @Test func aFailedLoginLeavesTheStatus() async throws {
        let mac = try Mac()
        await #expect(throws: CloudError.wrongLogin) { try await mac.sync.signIn(email: ani, password: "salah") }
        #expect(mac.reports.all.isEmpty)
        try await mac.signInAndUpload()
        await #expect(throws: CloudError.wrongLogin) { try await mac.sync.signIn(email: ani, password: "salah") }
        #expect(mac.reports.all == [.uploading, done])
        await mac.changed()
        #expect(await mac.reports.next() == done)
    }

    @Test func signingOutDuringALoginWins() async throws {
        let mac = try Mac(), gate = Gate()
        await mac.server.set { request, _ in
            if request.url!.path == "/auth/v1/token" { await gate.pass() }
            return .normal
        }
        let sync = mac.sync!
        let login = Task { try await sync.signIn(email: ani, password: "benar") }
        await gate.arrived()
        await sync.signOut()
        gate.open()
        await #expect(throws: CloudError.signedOut) { try await login.value }
        await sync.settle()
        #expect(mac.reports.all == [.signedOut(expired: false)])
        #expect(await mac.server.writes.isEmpty)
        #expect(await mac.sessions.read() == nil)
    }

    @Test func startingWithoutASessionIsSignedOut() async throws {
        let mac = try Mac()
        await mac.sync.changed()
        await mac.sync.start()
        #expect(await mac.reports.next() == .signedOut(expired: false))
        await mac.sync.changed()
        await mac.sync.uploadEverything()
        await mac.sync.settle()
        #expect(!mac.pauses.isWaiting)
        #expect(await mac.server.logins == 0)
        #expect(await mac.server.writes.isEmpty)
    }

    @Test func aRefusedSessionSendsNothingUntilTheNextLogin() async throws {
        let mac = try Mac(jobs: [savedJob([message("Halo")])])
        try await mac.signInAndUpload()
        await mac.server.set { _, _ in .answer(401, #"{"code":401,"error_code":"session_not_found","msg":"Session not found"}"#) }
        mac.workflows = Workflow.builtIns
        await mac.changed(workflows: mac.workflows)
        #expect(await mac.reports.next() == .uploading)
        #expect(await mac.reports.next() == .signedOut(expired: true))
        #expect(mac.reports.user == nil)
        await mac.server.work()

        let sent = await mac.server.writes.count
        await mac.sync.changed()
        await mac.sync.uploadEverything()
        await mac.sync.settle()
        #expect(!mac.pauses.isWaiting)
        #expect(await mac.server.writes.count == sent)
        #expect(mac.reports.all.last == .signedOut(expired: true))

        try await mac.signInAndUpload()
        try await mac.expectCopied()
    }

    @Test func signingOutIsReportedBeforeTheServerAnswers() async throws {
        let mac = try Mac(jobs: [savedJob([message("Halo")])]), sending = Gate(), leaving = Gate()
        await mac.server.set { request, _ in
            if request.url!.path == "/auth/v1/logout" { await leaving.pass() }
            if request.isUpsertOfJobs { await sending.pass() }
            return .normal
        }
        try await mac.signIn()
        await sending.arrived()
        #expect(await mac.reports.next() == .uploading)
        let sync = mac.sync!
        let signOut = Task { await sync.signOut() }
        #expect(await mac.reports.next() == .signedOut(expired: false))
        await leaving.arrived()

        // Kiriman yang sedang berjalan tidak dilanjutkan dan tidak mengubah status.
        let sent = await mac.server.writes.count
        sending.open()
        await sync.settle()
        await sync.changed()
        #expect(!mac.pauses.isWaiting)
        #expect(await mac.server.writes.count == sent)
        #expect(mac.reports.all == [.uploading, .signedOut(expired: false)])
        leaving.open()
        await signOut.value

        await mac.server.work()
        try await mac.signInAndUpload()
        try await mac.expectCopied()
    }

    @Test(arguments: [true, false])
    func theOwnerCanTellWhetherTheSessionIsSaved(works: Bool) async throws {
        let mac = try Mac(sessions: MemorySessions(works: works))
        try await mac.signInAndUpload()
        #expect(await mac.sync.isSessionSaved == works)
    }

    // MARK: - Ditolak dan SQLite gagal

    @Test func aRejectedRowWaitsForAChangeOrTheOwner() async throws {
        let mac = try Mac(jobs: [savedJob([message("Halo")])])
        await mac.server.set { request, _ in
            request.isUpsertOfJobs ? .answer(400, #"{"message":"baris tidak sah"}"#) : .normal
        }
        try await mac.signIn()
        #expect(await mac.reports.next() == .uploading)
        #expect(await mac.reports.next() == .failed("baris tidak sah"))
        #expect(await mac.pauses.next() == .seconds(5))
        let sent = await mac.server.writes.count
        mac.pauses.pass()
        await mac.sync.settle()
        #expect(!mac.pauses.isWaiting)
        #expect(await mac.server.writes.count == sent)

        await mac.changed()
        #expect(await mac.reports.next() == .uploading)
        #expect(await mac.reports.next() == .failed("baris tidak sah"))
        #expect(await mac.server.writes.count == sent + 1)
        #expect(await mac.pauses.next() == .seconds(5))

        await mac.server.work()
        await mac.sync.uploadEverything()
        #expect(!mac.pauses.isWaiting)
        #expect(await mac.reports.next() == .uploading)
        #expect(await mac.reports.next() == done)
        try await mac.expectCopied()
    }

    @Test(arguments: ["INSERT ON uploaded", "INSERT ON cloudAccount", "DELETE ON cloudAccount"])
    func aFailingDatabaseIsReportedWithoutLooping(event: String) async throws {
        let mac = try Mac(jobs: [savedJob([message("Halo")])])
        if event.hasPrefix("DELETE") { try await mac.signInAndUpload() }
        mac.execute("CREATE TRIGGER gagal BEFORE \(event) BEGIN SELECT RAISE(FAIL, 'disk penuh'); END")
        if event.hasPrefix("DELETE") {
            await mac.sync.uploadEverything()
        } else {
            try await mac.signIn()
            #expect(await mac.reports.next() == .uploading)
        }
        guard case .unreadable(let text) = await mac.reports.next() else {
            Issue.record("Kegagalan SQLite tidak dilaporkan")
            return
        }
        #expect(text.hasPrefix("Data di Mac tidak bisa dibaca atau dicatat") && text.contains("disk penuh"))
        #expect(await mac.pauses.next() == .seconds(5))
        let sent = await mac.server.writes.count
        mac.pauses.pass()
        await mac.sync.settle()
        #expect(!mac.pauses.isWaiting)
        #expect(await mac.server.writes.count == sent)

        mac.execute("DROP TRIGGER gagal")
        await mac.sync.uploadEverything()
        #expect(await mac.reports.next() == .uploading)
        #expect(await mac.reports.next() == done)
        try await mac.expectCopied()
    }

    /// Hanya kegagalannya yang tampil; putaran lama tidak boleh menutupinya dengan "selesai".
    @Test func aFailedResetStopsTheRunningRound() async throws {
        let mac = try Mac(jobs: [savedJob([message("Halo")])]), gate = Gate()
        await mac.server.set { request, _ in
            if request.isUpsertOfJobs { await gate.pass() }
            return .normal
        }
        try await mac.signIn()
        await gate.arrived()
        let sent = await mac.server.writes.count
        mac.execute("CREATE TRIGGER gagal BEFORE DELETE ON cloudAccount BEGIN SELECT RAISE(FAIL, 'disk penuh'); END")
        await mac.sync.uploadEverything()
        gate.open()
        await mac.sync.round?.value
        #expect(await mac.server.writes.count == sent)
        #expect(mac.reports.all.count == 2)
        guard case .unreadable = mac.reports.all.last else {
            Issue.record("Kegagalan SQLite tidak dilaporkan")
            return
        }
    }

    // MARK: - Umur

    /// Termasuk kalau sesinya sendiri belum bisa dibuka.
    @Test(arguments: [false, true])
    func aWaitDoesNotKeepTheSyncAlive(reopens: Bool) async throws {
        let mac = try Mac()
        if reopens {
            try await mac.signInAndUpload()
            mac.open()
        }
        await mac.server.set { [reopens] request, _ in reopens || request.table != nil ? .trouble(.offline) : .normal }
        if reopens { await mac.sync.start() } else { try await mac.signIn() }
        #expect(await mac.pauses.next() == .seconds(5))
        // Jedanya dibatalkan oleh `deinit`; kalau `CloudSync` tertahan, tes ini kehabisan waktu.
        mac.close()
        await mac.pauses.cancelled()
        #expect(!mac.pauses.isWaiting)
    }
}

private extension URLRequest {
    var isUpsertOfJobs: Bool { url!.path == "/rest/v1/jobs" && isUpsert }
}
