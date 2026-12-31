import Foundation
import GRDB
import NailCore

/// Status di disk: project, pekerjaan, alur, dan tim dalam satu file `nail.sqlite`.
public final class NailDatabase: Sendable {
    public struct State: Sendable {
        public var folders: [ProjectFolder]
        /// Urut dari yang dibuat lebih dulu.
        public var jobs: [SavedJob]
        /// Nil kalau belum pernah disimpan.
        public var workflows: WorkflowChanges?
        /// Nil kalau belum pernah disimpan atau rusak.
        public var team: TeamChanges?
        /// Benar juga untuk tim yang rusak: tahapnya sudah pernah diberi peran.
        public var isTeamSaved = false
        /// Data rusak yang dilewati saat dibaca. Baris pekerjaan dan project dibiarkan, kecuali project
        /// yang disimpan lagi dengan path sama. Alur dan tim yang rusak diganti saat disimpan lagi, setelah
        /// isinya disalin ke `alur-rusak.json` atau `tim-rusak.json`.
        public var unreadable: Int
    }

    public enum OpenError: LocalizedError {
        case newerVersion

        public var errorDescription: String? { "Data ini dibuat Nail yang lebih baru." }
    }

    let queue: DatabaseQueue
    public let directory: URL

    public init(directory: URL) throws {
        self.directory = directory
        // Percakapan dan dokumen pemilik tidak perlu terbaca pengguna lain di Mac ini.
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        // Tanpa WAL, supaya cadangannya cukup satu file.
        var configuration = Configuration()
        configuration.busyMode = .timeout(5)
        queue = try DatabaseQueue(path: directory.appendingPathComponent("nail.sqlite").path,
                                  configuration: configuration)
        let migrator = Schema.migrator
        if try queue.read(migrator.hasBeenSuperseded) { throw OpenError.newerVersion }
        try migrator.migrate(queue)
    }

    public func load() throws -> State {
        try queue.read(Self.state)
    }

    /// Membaca semuanya di dalam transaksi pemanggil.
    static func state(in db: Database) throws -> State {
        var unreadable = 0
        func read<T>(_ value: () throws -> T) -> T? {
            do { return try value() } catch {
                unreadable += 1
                return nil
            }
        }
        let folders = try Row.fetchAll(db, sql: "SELECT * FROM project ORDER BY position").compactMap { row in
            read { try Self.folder(row) }
        }
        let jobs = try Row.fetchAll(db, sql: "SELECT * FROM job ORDER BY createdAt").compactMap { row in
            read { try Self.job(row, in: db) }
        }
        let workflows = try Row.fetchOne(db, sql: "SELECT body FROM workflowChanges").flatMap { row in
            read { try Self.changes(row) as WorkflowChanges }
        }
        let teamRow = try Row.fetchOne(db, sql: "SELECT body FROM team")
        let team = teamRow.flatMap { row in read { try Self.changes(row) as TeamChanges } }
        return State(folders: folders, jobs: jobs, workflows: workflows,
                     team: team, isTeamSaved: teamRow != nil, unreadable: unreadable)
    }

    public func save(_ job: SavedJob) throws {
        try queue.write { try Self.write(job, to: $0) }
    }

    public func save(_ folders: [ProjectFolder]) throws {
        try queue.write { try Self.write(folders, to: $0) }
    }

    public func save(_ workflows: WorkflowChanges) throws {
        try queue.write { try write(workflows, to: .workflows, in: $0) }
    }

    public func save(_ team: TeamChanges) throws {
        try queue.write { try write(team, to: .team, in: $0) }
    }

    /// Tim pertama dan alur yang tahapnya baru diberi peran, bersamaan supaya pengisiannya tidak setengah jadi.
    /// `workflows` nil kalau alurnya tidak boleh ditulis.
    public func saveFirstTeam(_ team: TeamChanges, workflows: WorkflowChanges?) throws {
        try queue.write { db in
            if let workflows { try write(workflows, to: .workflows, in: db) }
            try write(team, to: .team, in: db)
        }
    }

    /// Tabel satu baris berisi perubahan pemilik terhadap bawaan.
    private enum Library: String {
        case workflows = "workflowChanges", team

        /// Nama cadangan kalau isinya rusak.
        var copyName: String { self == .team ? "tim-rusak" : "alur-rusak" }
    }

    private func write<Item>(_ changes: LibraryChanges<Item>, to table: Library, in db: Database) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let body = try encoder.encode(changes)
        try keepDamaged(table, as: Item.self, in: db)
        try db.execute(sql: """
            INSERT INTO \(table.rawValue) (id, body) VALUES (1, ?)
            ON CONFLICT DO UPDATE SET body = excluded.body
            """, arguments: [body])
    }

    // MARK: - Project nyata

    public func profile(for path: String) throws -> ProjectProfile? {
        try queue.read { db in
            try Data.fetchOne(db, sql: "SELECT body FROM profile WHERE path = ?", arguments: [path])
        }.map { try JSONDecoder().decode(ProjectProfile.self, from: $0) }
    }

    public func save(_ profile: ProjectProfile, for path: String) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let body = try encoder.encode(profile)
        try queue.write { db in
            try db.execute(sql: """
                INSERT INTO profile (path, body) VALUES (?, ?) ON CONFLICT DO UPDATE SET body = excluded.body
                """, arguments: [path, body])
        }
    }

    /// Proses yang belum dicatat berhenti. Setelah Nail mati mendadak, isinya yang mungkin masih berjalan.
    public func processes() throws -> [ProcessMark] {
        try queue.read { db in
            try Row.fetchAll(db, sql: "SELECT * FROM process").map { row in
                ProcessMark(pid: try row.decode(forColumn: "pid"),
                            startedAt: Date(timeIntervalSinceReferenceDate: try row.decode(forColumn: "startedAt")),
                            marker: try row.decode(forColumn: "marker"))
            }
        }
    }

    public func remember(_ mark: ProcessMark) throws {
        try queue.write { db in
            try db.execute(sql: "INSERT OR REPLACE INTO process (pid, startedAt, marker) VALUES (?, ?, ?)",
                           arguments: [mark.pid, mark.startedAt.timeIntervalSinceReferenceDate, mark.marker])
        }
    }

    public func forget(_ mark: ProcessMark) throws {
        try queue.write { db in
            try db.execute(sql: "DELETE FROM process WHERE pid = ? AND startedAt = ?",
                           arguments: [mark.pid, mark.startedAt.timeIntervalSinceReferenceDate])
        }
    }

    /// Alur atau tim tersimpan yang tidak bisa dibaca adalah satu-satunya salinan buatan pemilik, jadi isinya
    /// disalin dulu sebelum diganti. Salinan lama tidak pernah ditimpa.
    private func keepDamaged<Item>(_ table: Library, as: Item.Type, in db: Database) throws
    where Item: Identifiable & Codable & Equatable & Sendable, Item.ID == String {
        guard let row = try Row.fetchOne(db, sql: "SELECT body, CAST(body AS BLOB) AS bytes FROM \(table.rawValue)"),
              (try? Self.changes(row) as LibraryChanges<Item>) == nil else { return }
        var copy = directory.appendingPathComponent("\(table.copyName).json")
        var number = 2
        while FileManager.default.fileExists(atPath: copy.path) {
            copy = directory.appendingPathComponent("\(table.copyName) \(number).json")
            number += 1
        }
        try (row.decode(forColumn: "bytes") as Data).write(to: copy, options: .withoutOverwriting)
    }

    // MARK: - Baris

    private static func folder(_ row: Row) throws -> ProjectFolder {
        ProjectFolder(name: try row.decode(forColumn: "name"), path: try row.decode(forColumn: "path"))
    }

    private static func changes<Item>(_ row: Row) throws -> LibraryChanges<Item> {
        try JSONDecoder().decode(LibraryChanges<Item>.self, from: row.decode(forColumn: "body"))
    }

    /// Satu baris yang akan disimpan, per nama kolom.
    private typealias Values = [String: DatabaseValue]

    /// Menulis satu pekerjaan di dalam transaksi pemanggil.
    static func write(_ job: SavedJob, to db: Database) throws {
        let parts = try job.parts()
        let id = parts.id.uuidString.databaseValue
        try sync("job", key: "id", owner: ("id", id), rows: [[
            "id": id,
            "title": parts.title.databaseValue,
            "folder": parts.folder?.databaseValue ?? .null,
            "createdAt": parts.createdAt.timeIntervalSinceReferenceDate.databaseValue,
            "savedAt": parts.savedAt.timeIntervalSinceReferenceDate.databaseValue,
            "body": parts.body.databaseValue,
        ]], in: db)
        try sync("message", key: "id", owner: ("jobID", id), rows: parts.messages.map { message in
            ["jobID": id,
             "id": message.id.uuidString.databaseValue,
             "stageID": message.stageID.databaseValue,
             "position": message.position.databaseValue,
             "fromOwner": message.fromOwner.databaseValue,
             "text": message.text.databaseValue]
        }, in: db)
        try sync("document", key: "stageID", owner: ("jobID", id), rows: parts.documents.map { stageID, text in
            ["jobID": id, "stageID": stageID.databaseValue, "text": text.databaseValue]
        }, in: db)
        try sync("comment", key: "id", owner: ("jobID", id), rows: parts.comments.map { comment in
            ["jobID": id,
             "id": comment.id.uuidString.databaseValue,
             "kind": comment.kind.rawValue.databaseValue,
             "stageID": comment.stageID?.databaseValue ?? .null,
             "position": comment.position.databaseValue,
             "body": comment.body.databaseValue]
        }, in: db)
        try sync("run", key: "id", owner: ("jobID", id), rows: parts.runs.map { run in
            ["jobID": id,
             "id": run.id.uuidString.databaseValue,
             "position": run.position.databaseValue,
             "start": run.start.timeIntervalSinceReferenceDate.databaseValue,
             "end": run.end?.timeIntervalSinceReferenceDate.databaseValue ?? .null,
             "body": run.body.databaseValue]
        }, in: db)
    }

    /// Menulis daftar project di dalam transaksi pemanggil.
    static func write(_ folders: [ProjectFolder], to db: Database) throws {
        try sync("project", key: "path", rows: folders.enumerated().map { position, folder in
            ["path": folder.path.databaseValue,
             "name": folder.name.databaseValue,
             "position": position.databaseValue]
        }, keeping: { (try? folder($0)) == nil }, in: db)
    }

    /// Menyamakan baris `table` (semuanya, atau milik `owner` saja) dengan `rows`: hanya yang isinya
    /// berbeda yang ditulis, dan yang tidak ada lagi dihapus, kecuali yang dipertahankan `keeping`.
    /// `key` membedakan baris di dalamnya.
    private static func sync(_ table: String, key: String, owner: (column: String, value: DatabaseValue)? = nil,
                             rows: [Values], keeping: (Row) -> Bool = { _ in false },
                             in db: Database) throws {
        let scope = owner.map { "\($0.column.quotedDatabaseIdentifier) = ?" } ?? "1"
        let scopeValues = owner.map { [$0.value] } ?? []
        var old: [DatabaseValue: Row] = [:]
        for row in try Row.fetchAll(db, sql: "SELECT * FROM \(table.quotedDatabaseIdentifier) WHERE \(scope)",
                                    arguments: StatementArguments(scopeValues)) {
            old[row[key]] = row
        }
        for values in rows {
            let existing = old.removeValue(forKey: values[key] ?? .null)
            if let existing, values.allSatisfy({ existing[$0.key] as DatabaseValue == $0.value }) { continue }
            let columns = values.keys.map(\.quotedDatabaseIdentifier)
            // Bukan INSERT OR REPLACE: itu menghapus baris lama, dan baris turunannya ikut hilang.
            try db.execute(sql: """
                INSERT INTO \(table.quotedDatabaseIdentifier) (\(columns.joined(separator: ", ")))
                VALUES (\(databaseQuestionMarks(count: columns.count)))
                ON CONFLICT DO UPDATE SET \(columns.map { "\($0) = excluded.\($0)" }.joined(separator: ", "))
                """, arguments: StatementArguments(Array(values.values)))
        }
        for (gone, row) in old where !keeping(row) {
            try db.execute(sql: """
                DELETE FROM \(table.quotedDatabaseIdentifier) WHERE \(scope) AND \(key.quotedDatabaseIdentifier) = ?
                """, arguments: StatementArguments(scopeValues + [gone]))
        }
    }

    /// Menyusun satu pekerjaan dari barisnya. Baris yang rusak membuat seluruh pekerjaan gagal dibaca.
    static func job(_ row: Row, in db: Database) throws -> SavedJob {
        let id: String = try row.decode(forColumn: "id")
        func rows<T>(_ table: String, _ value: (Row) throws -> T) throws -> [T] {
            try Row.fetchAll(db, sql: "SELECT * FROM \(table.quotedDatabaseIdentifier) WHERE jobID = ?",
                             arguments: [id]).map(value)
        }
        func uuid(_ text: String) throws -> UUID {
            guard let uuid = UUID(uuidString: text) else { throw CocoaError(.coderInvalidValue) }
            return uuid
        }
        func date(_ row: Row, _ column: String) throws -> Date {
            Date(timeIntervalSinceReferenceDate: try row.decode(forColumn: column))
        }

        let messages = try rows("message") { row in
            JobParts.Message(id: try uuid(row.decode(forColumn: "id")),
                             stageID: try row.decode(forColumn: "stageID"),
                             position: try row.decode(forColumn: "position"),
                             fromOwner: try row.decode(forColumn: "fromOwner"),
                             text: try row.decode(forColumn: "text"))
        }
        let documents: [(String, String)] = try rows("document") { row in
            (try row.decode(forColumn: "stageID"), try row.decode(forColumn: "text"))
        }
        let comments = try rows("comment") { row in
            guard let kind = JobParts.CommentKind(rawValue: try row.decode(forColumn: "kind")) else {
                throw CocoaError(.coderInvalidValue)
            }
            return JobParts.Comment(id: try uuid(row.decode(forColumn: "id")), kind: kind,
                                    stageID: try row.decode(forColumn: "stageID"),
                                    position: try row.decode(forColumn: "position"),
                                    body: try row.decode(forColumn: "body"))
        }
        let runs = try rows("run") { row in
            JobParts.Run(id: try uuid(row.decode(forColumn: "id")),
                         position: try row.decode(forColumn: "position"),
                         start: try date(row, "start"),
                         end: try (row.decode(forColumn: "end") as Double?).map(Date.init(timeIntervalSinceReferenceDate:)),
                         body: try row.decode(forColumn: "body"))
        }
        return try SavedJob(JobParts(
            id: try uuid(id), title: try row.decode(forColumn: "title"), folder: try row.decode(forColumn: "folder"),
            createdAt: try date(row, "createdAt"), savedAt: try date(row, "savedAt"),
            body: try row.decode(forColumn: "body"), messages: messages,
            documents: Dictionary(uniqueKeysWithValues: documents), comments: comments, runs: runs))
    }
}
