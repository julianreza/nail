import Foundation
import NailCore
import NailStore

public enum CloudStatus: Equatable, Sendable {
    case signedOut(expired: Bool)
    case uploading
    case upToDate(Date)
    /// `offline` atau `busy`; dicoba lagi sendiri.
    case waiting(CloudError)
    /// Ditolak server; dicoba lagi saat data berubah atau diminta.
    case failed(String)
    /// SQLite gagal dibaca atau ditulis; dicoba lagi seperti `failed`.
    case unreadable(String)
}

/// Menyamakan Supabase dengan SQLite. Yang dikirim adalah selisihnya dengan catatan `uploaded`, jadi
/// kiriman yang gagal di titik mana pun ditemukan lagi oleh putaran berikutnya.
public actor CloudSync {
    private enum Phase {
        case idle
        /// Menggabungkan perubahan beruntun.
        case gathering
        /// Lima detik setelah gagal; perubahan pun menunggu.
        case cooling
        /// Sisa jeda sebelum mencoba lagi; perubahan memotongnya.
        case retrying
        case running
    }

    private static let gatherTime = Duration.seconds(2), coolTime = Duration.seconds(5)
    private static let retryTimes: [Duration] = [.seconds(5), .seconds(15), .seconds(60), .seconds(300)]

    private let database: NailDatabase
    private let client: CloudClient
    private let project: URL
    private let pause: @Sendable (Duration) async throws -> Void
    private let send: @Sendable (CloudStatus, CloudUser?) -> Void
    private var lastReport: (status: CloudStatus, user: CloudUser?)?
    private var workflows: [Workflow]

    /// True sejak ada sesi yang bisa dicoba sampai pemilik keluar atau sesinya ditolak.
    private var isActive = false
    private var user: CloudUser?
    /// Naik setiap kali pemilik keluar, supaya login yang selesai sesudahnya tidak dipakai.
    private var signOuts = 0

    private var phase = Phase.idle
    private(set) var waiting: Task<Void, Never>?
    /// Tidak pernah dibatalkan: server bisa tetap memproses permintaan yang dibatalkan, dan isinya
    /// menimpa kiriman yang lebih baru.
    private(set) var round: Task<Void, Never>?
    /// Naik setiap kali putaran yang berjalan digantikan. Hasil putaran lama tidak dicatat atau dilaporkan.
    private var generation = 0
    /// Ada perubahan setelah SQLite terakhir dibaca.
    private var isDirty = false
    /// Kegagalan beruntun yang dicoba lagi sendiri.
    private var failures = 0

    public init(database: NailDatabase, client: CloudClient, project: URL, workflows: [Workflow],
                pause: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) },
                report: @escaping @Sendable (CloudStatus, CloudUser?) -> Void) {
        self.database = database
        self.client = client
        self.project = project
        self.workflows = workflows
        self.pause = pause
        send = report
    }

    deinit { waiting?.cancel() }

    /// False kalau login tidak bertahan setelah Nail ditutup.
    public var isSessionSaved: Bool { get async { await client.isSessionSaved } }

    // MARK: - Dipanggil app

    /// Melanjutkan sesi yang tersimpan. Hasilnya datang lewat `report`.
    public func start() async {
        guard !isActive else { return }
        isActive = true
        startRound()
    }

    public func signIn(email: String, password: String) async throws(CloudError) {
        let started = signOuts
        let user = try await client.signIn(email: email, password: password)
        guard started == signOuts else {
            await client.signOut()
            throw .signedOut
        }
        self.user = user
        isActive = true
        failures = 0
        // Putarannya bisa menunggu permintaan lama sampai 30 detik.
        report(.uploading, user)
        startRound()
    }

    public func signOut() async {
        signOuts += 1
        close(expired: false)
        await client.signOut()
    }

    /// Dipanggil setelah SQLite disimpan. `workflows` mengganti daftar alur yang dipakai seterusnya.
    public func changed(workflows: [Workflow]? = nil) {
        if let workflows { self.workflows = workflows }
        guard isActive else { return }
        isDirty = true
        switch phase {
        case .idle, .retrying: wait(Self.gatherTime, as: .gathering)
        case .gathering, .cooling, .running: break
        }
    }

    /// Mengirim ulang semuanya dan menandai baris yang hanya ada di server. Juga untuk "Coba lagi".
    public func uploadEverything() async {
        guard isActive else { return }
        failures = 0
        // Putaran lama tidak boleh berlanjut, juga kalau catatannya gagal dikosongkan.
        generation += 1
        do {
            try database.forgetUploads()
            startRound()
        } catch {
            fail(error)
        }
    }

    /// `.uploading` tidak diulang, karena login sudah melaporkannya sebelum putarannya mulai.
    private func report(_ status: CloudStatus, _ user: CloudUser?) {
        if status == .uploading, let lastReport, lastReport == (status, user) { return }
        lastReport = (status, user)
        send(status, user)
    }

    // MARK: - Jadwal

    private func startRound() {
        waiting?.cancel()
        generation += 1
        phase = .running
        isDirty = false
        round = Task { [weak self, generation, previous = round] in
            // Yang baru mulai mengirim setelah permintaan lama benar-benar selesai.
            await previous?.value
            await self?.run(generation)
        }
    }

    private func wait(_ duration: Duration, as phase: Phase) {
        waiting?.cancel()
        self.phase = phase
        waiting = Task { [weak self, pause] in
            guard (try? await pause(duration)) != nil else { return }
            await self?.waited()
        }
    }

    private func waited() {
        guard !Task.isCancelled else { return }
        guard phase == .cooling, !isDirty else { return startRound() }
        // Tanpa `failures`, kegagalannya hanya dicoba lagi saat ada perubahan.
        guard failures > 0 else { return phase = .idle }
        let rest = Self.retryTimes[min(failures, Self.retryTimes.count) - 1] - Self.coolTime
        if rest > .zero { wait(rest, as: .retrying) } else { startRound() }
    }

    private func fail(_ error: any Error) {
        switch error as? CloudError {
        case .signedOut, .wrongLogin:
            return close(expired: true)
        case let reason? where reason == .offline || reason == .busy:
            failures += 1
            report(.waiting(reason), user)
        case .rejected(let message):
            failures = 0
            report(.failed(message), user)
        default:
            failures = 0
            report(.unreadable("Data di Mac tidak bisa dibaca atau dicatat: \(error.localizedDescription)"), user)
        }
        wait(Self.coolTime, as: .cooling)
    }

    private func close(expired: Bool) {
        waiting?.cancel()
        generation += 1
        phase = .idle
        isActive = false
        user = nil
        failures = 0
        report(.signedOut(expired: expired), nil)
    }

    // MARK: - Satu putaran

    private func run(_ started: Int) async {
        guard started == generation else { return }
        let session = await client.epoch
        do {
            let user = try await client.resume()
            try await ensureCurrent(started, session)
            guard let user else { return close(expired: false) }
            self.user = user
            isDirty = false
            try await copy(for: user, started, session)
            failures = 0
            // Agent yang bekerja menyimpan terus, jadi perubahan selama putaran juga digabung dulu.
            if isDirty { return wait(Self.gatherTime, as: .gathering) }
            phase = .idle
            report(.upToDate(.now), user)
        } catch {
            // Digantikan login, keluar, atau unggah ulang, yang mengatur kelanjutannya sendiri.
            guard (try? await ensureCurrent(started, session)) != nil else { return }
            fail(error)
        }
    }

    /// Diperiksa setelah setiap permintaan. Client bisa sudah berganti akun sebelum `signIn` di sini
    /// selesai, jadi masa sesinya ikut dicocokkan.
    private func ensureCurrent(_ started: Int, _ session: Int) async throws {
        let current = await client.epoch
        guard current == session, started == generation else { throw CancellationError() }
    }

    private func copy(for user: CloudUser, _ started: Int, _ session: Int) async throws {
        let account = "\(project.absoluteString) \(user.id.uuidString)"
        let source = try database.cloudSource()
        let rows = cloudRows(source, workflows: workflows).map(Outgoing.init)
        var uploaded = try database.uploaded(account: account)
        let isReadable = source.state.unreadable == 0 && source.damagedJobs.isEmpty
        if uploaded != nil, isReadable, try !database.isFullyMarked(account: account) {
            // Penandaan yang dulu dilewati disusulkan sekali. Catatannya dikosongkan lebih dulu, supaya baris
            // yang telanjur ditandai tetap dikirim lagi kalau putaran ini terputus.
            try database.forgetUploads()
            uploaded = nil
        }

        let hashes = Dictionary(uniqueKeysWithValues: (uploaded ?? []).map { ([$0.table, $0.key], $0.hash) })
        let changed = rows.filter { hashes[$0.id] != $0.record.hash }
        // Yang tidak terbaca bukan yang dihapus. Project dan alur yang rusak tidak bisa dikenali satu per
        // satu, jadi selama ada data rusak kedua tabel itu tidak ditandai.
        let tables = CloudTable.allCases.filter { source.state.unreadable == 0 || ![.projects, .workflows].contains($0) }
        let present = Set(rows.map(\.id)), damaged = Set(source.damagedJobs.map(\.uuidString))
        let gone = (uploaded ?? []).filter { !present.contains([$0.table, $0.key]) && !damaged.contains($0.jobID) }
        let missing = tables.map { table in (table, gone.filter { $0.table == table.rawValue }) }.filter { !$0.1.isEmpty }

        if uploaded != nil, changed.isEmpty, missing.isEmpty { return }
        report(.uploading, user)
        if uploaded == nil {
            for table in tables {
                try await client.markAllDeleted(in: table, except: source.damagedJobs)
                try await ensureCurrent(started, session)
            }
            try database.startUpload(account: account, isFullyMarked: isReadable)
        }
        // Dicatat tanpa sidik jari sebelum dikirim. Kalau jawabannya hilang, server mungkin sudah berubah,
        // jadi baris itu harus dikirim atau ditandai lagi walau SQLite kembali seperti semula.
        for batch in batches(changed) {
            try database.recordUploaded(batch.map(\.record.unconfirmed), removed: [])
            try await client.upsert(batch.map(\.row))
            try await ensureCurrent(started, session)
            try database.recordUploaded(batch.map(\.record), removed: [])
        }
        for (table, rows) in missing {
            try database.recordUploaded(rows.map(\.unconfirmed), removed: [])
            try await client.markDeleted(rows, in: table)
            try await ensureCurrent(started, session)
            try database.recordUploaded([], removed: rows)
        }
    }
}

private extension UploadedRow {
    /// Sudah dikirim, tetapi belum tentu diterima. Sidik jari kosong tidak pernah cocok.
    var unconfirmed: UploadedRow { UploadedRow(table: table, key: key, jobID: jobID, hash: "") }
}

/// Satu baris yang siap dikirim, dengan catatannya kalau diterima.
private struct Outgoing {
    let row: CloudRow
    let record: UploadedRow
    var id: [String] { [record.table, record.key] }

    init(_ row: CloudRow) {
        self.row = row
        record = UploadedRow(table: row.table.rawValue, key: row.key, jobID: row.jobID?.uuidString ?? "", hash: row.hash)
    }
}

/// Satu kelompok menjadi satu permintaan: satu tabel, paling banyak 200 baris atau 1 MB. Baris yang
/// lebih besar dari itu dikirim sendiri.
private func batches(_ rows: [Outgoing]) -> [[Outgoing]] {
    var batches: [[Outgoing]] = [], size = 0
    for row in rows.sorted(by: { $0.row.table.order < $1.row.table.order }) {
        // Ditambah `"deleted_at":null` dari client dan tanda bacanya.
        let length = encoded(row.row.values).count + 20
        if let last = batches.last, last.count < 200, size + length <= 1_000_000, last[0].row.table == row.row.table {
            batches[batches.count - 1].append(row)
            size += length
        } else {
            batches.append([row])
            size = length
        }
    }
    return batches
}

private extension CloudTable {
    var order: Int { Self.allCases.firstIndex(of: self)! }
}
