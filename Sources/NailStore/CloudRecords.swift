import Foundation
import GRDB
import NailCore

/// Isi database yang disusun menjadi baris Supabase.
public struct CloudSource: Sendable {
    public var state: NailDatabase.State
    /// Path project ke id-nya di Supabase. Project yang barisnya rusak tidak ada di sini.
    public var projectIDs: [String: UUID]
    /// Barisnya ada, tetapi isinya tidak terbaca. Bukan pekerjaan yang dihapus.
    public var damagedJobs: Set<UUID>
}

/// Satu baris yang sudah dikirim. `hash` kosong berarti jawaban servernya belum diterima, dan `jobID`
/// kosong berarti bukan milik pekerjaan.
public struct UploadedRow: Sendable, Equatable {
    public var table, key, jobID, hash: String

    public init(table: String, key: String, jobID: String, hash: String) {
        self.table = table
        self.key = key
        self.jobID = jobID
        self.hash = hash
    }
}

extension NailDatabase {
    /// Project yang belum memiliki id mendapatkannya di sini.
    public func cloudSource() throws -> CloudSource {
        try queue.write { db in
            let state = try Self.state(in: db)
            var projectIDs: [String: UUID] = [:]
            for folder in state.folders {
                let row = try Row.fetchOne(db, sql: "SELECT cloudID FROM project WHERE path = ?", arguments: [folder.path])
                if let text = try? row?.decode(String.self, forColumn: "cloudID"), let id = UUID(uuidString: text) {
                    projectIDs[folder.path] = id
                } else {
                    let id = UUID()
                    try db.execute(sql: "UPDATE project SET cloudID = ? WHERE path = ?",
                                   arguments: [id.uuidString, folder.path])
                    projectIDs[folder.path] = id
                }
            }
            let stored = try Row.fetchAll(db, sql: "SELECT id FROM job").compactMap { row in
                (try? row.decode(String.self, forColumn: "id")).flatMap(UUID.init(uuidString:))
            }
            return CloudSource(state: state, projectIDs: projectIDs,
                               damagedJobs: Set(stored).subtracting(state.jobs.map(\.job.id)))
        }
    }

    /// Nil kalau belum pernah mengunggah, atau yang tercatat milik akun lain.
    public func uploaded(account: String) throws -> [UploadedRow]? {
        try queue.read { db in
            guard try String.fetchOne(db, sql: "SELECT account FROM cloudAccount") == account else { return nil }
            return try Row.fetchAll(db, sql: "SELECT * FROM uploaded ORDER BY tableName, key").map { row in
                UploadedRow(table: try row.decode(forColumn: "tableName"), key: try row.decode(forColumn: "key"),
                            jobID: try row.decode(forColumn: "jobID"), hash: try row.decode(forColumn: "hash"))
            }
        }
    }

    /// Mengosongkan catatan unggahan, lalu mencatat akun yang dipakai mulai sekarang. `isFullyMarked` false
    /// kalau ada baris server yang belum boleh ditandai terhapus.
    public func startUpload(account: String, isFullyMarked: Bool) throws {
        try queue.write { db in
            try Self.forgetUploads(in: db)
            try db.execute(sql: "INSERT INTO cloudAccount (id, account, isFullyMarked) VALUES (1, ?, ?)",
                           arguments: [account, isFullyMarked])
        }
    }

    /// False juga kalau akun ini belum pernah mengunggah.
    public func isFullyMarked(account: String) throws -> Bool {
        try queue.read { db in
            try Bool.fetchOne(db, sql: "SELECT isFullyMarked FROM cloudAccount WHERE account = ?", arguments: [account]) ?? false
        }
    }

    public func recordUploaded(_ rows: [UploadedRow], removed: [UploadedRow]) throws {
        try queue.write { db in
            for row in removed {
                try db.execute(sql: "DELETE FROM uploaded WHERE tableName = ? AND key = ?", arguments: [row.table, row.key])
            }
            for row in rows {
                try db.execute(sql: "INSERT OR REPLACE INTO uploaded (tableName, key, jobID, hash) VALUES (?, ?, ?, ?)",
                               arguments: [row.table, row.key, row.jobID, row.hash])
            }
        }
    }

    public func forgetUploads() throws {
        try queue.write(Self.forgetUploads)
    }

    private static func forgetUploads(in db: Database) throws {
        try db.execute(sql: "DELETE FROM uploaded; DELETE FROM cloudAccount")
    }
}
