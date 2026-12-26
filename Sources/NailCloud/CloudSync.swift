import Foundation
import NailCore
import NailStore

public enum CloudStatus: Equatable, Sendable {
    case signedOut(expired: Bool)
    case uploading
    case upToDate(Date)
    /// `offline` atau `busy`; dicoba lagi sendiri.
    case waiting(CloudError)
    /// Ditolak server atau SQLite gagal; dicoba lagi saat data berubah atau diminta.
    case failed(String)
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
    private let report: @Sendable (CloudStatus, CloudUser?) -> Void
    private var workflows: [Workflow]

    /// True sejak ada sesi yang bisa dicoba sampai pemilik keluar atau sesinya ditolak.
    private var isActive = false
    private var user: CloudUser?
    /// Naik setiap kali pemilik keluar, supaya login yang selesai sesudahnya tidak dipakai.
    private var signOuts = 0

    private var phase = Phase.idle
    private(set) var waiting: Task<Void, Never>?
    /// Dibatalkan berarti hasilnya tidak dicatat dan tidak dilaporkan lagi.
    private(set) var round: Task<Void, Never>?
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
        self.report = report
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
        round?.cancel()
        do {
            try database.forgetUploads()
            startRound()
        } catch {
            fail(error)
        }
    }

    // MARK: - Jadwal

    private func startRound() {
        waiting?.cancel()
        round?.cancel()
        phase = .running
        isDirty = false
        round = Task { [weak self, previous = round] in
            // Kiriman lama bisa masih berjalan; kalau tiba belakangan, isinya menimpa yang baru.
            await previous?.value
            await self?.run()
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
            report(.failed("Data di Mac tidak bisa dibaca atau dicatat: \(error.localizedDescription)"), user)
        }
        wait(Self.coolTime, as: .cooling)
    }

    private func close(expired: Bool) {
        waiting?.cancel()
        round?.cancel()
        phase = .idle
        isActive = false
        user = nil
        failures = 0
        report(.signedOut(expired: expired), nil)
    }

    // MARK: - Satu putaran

    private func run() async {
        guard !Task.isCancelled else { return }
        let session = await client.epoch
        do {
            let user = try await client.resume()
            try await ensureCurrent(session)
            guard let user else { return close(expired: false) }
            self.user = user
            var isReported = false
            repeat {
                isDirty = false
                try await copy(for: user, session, &isReported)
            } while isDirty
            failures = 0
            phase = .idle
            report(.upToDate(.now), user)
        } catch {
            // Digantikan login, keluar, atau unggah ulang, yang mengatur kelanjutannya sendiri.
            guard (try? await ensureCurrent(session)) != nil else { return }
            fail(error)
        }
    }

    /// Diperiksa setelah setiap permintaan. Client bisa sudah berganti akun sebelum `signIn` di sini
    /// selesai, jadi masa sesinya ikut dicocokkan.
    private func ensureCurrent(_ session: Int) async throws {
        let current = await client.epoch
        guard current == session, !Task.isCancelled else { throw CancellationError() }
    }

    private func copy(for user: CloudUser, _ session: Int, _ isReported: inout Bool) async throws {
        let account = "\(project.absoluteString) \(user.id.uuidString)"
        let source = try database.cloudSource()
        let rows = cloudRows(source, workflows: workflows).map(Outgoing.init)
        let uploaded = try database.uploaded(account: account)

        let hashes = Dictionary(uniqueKeysWithValues: (uploaded ?? []).map { ([$0.table, $0.key], $0.hash) })
        let changed = rows.filter { hashes[$0.id] != $0.record.hash }
        // Yang tidak terbaca bukan yang dihapus. Project dan alur yang rusak tidak bisa dikenali satu per
        // satu, jadi selama ada data rusak kedua tabel itu tidak ditandai.
        let tables = CloudTable.allCases.filter { source.state.unreadable == 0 || ![.projects, .workflows].contains($0) }
        let present = Set(rows.map(\.id)), damaged = Set(source.damagedJobs.map(\.uuidString))
        let gone = (uploaded ?? []).filter { !present.contains([$0.table, $0.key]) && !damaged.contains($0.jobID) }
        let missing = tables.map { table in (table, gone.filter { $0.table == table.rawValue }) }.filter { !$0.1.isEmpty }

        if uploaded != nil, changed.isEmpty, missing.isEmpty { return }
        if !isReported {
            isReported = true
            report(.uploading, user)
        }
        if uploaded == nil {
            for table in tables {
                try await client.markAllDeleted(in: table, except: source.damagedJobs)
                try await ensureCurrent(session)
            }
            try database.startUpload(account: account)
        }
        for batch in batches(changed) {
            try await client.upsert(batch.map(\.row))
            try await ensureCurrent(session)
            try database.recordUploaded(batch.map(\.record), removed: [])
        }
        for (table, rows) in missing {
            try await client.markDeleted(rows, in: table)
            try await ensureCurrent(session)
            try database.recordUploaded([], removed: rows)
        }
    }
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
