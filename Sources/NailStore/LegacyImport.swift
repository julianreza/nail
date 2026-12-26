import Foundation
import GRDB
import NailCore

extension NailDatabase {
    public struct ImportResult: Sendable, Equatable {
        public var jobs: Int
        public var unreadable: Int
        /// Pekerjaan yang isinya di JSON berbeda dan lebih baru daripada di database. Database tetap
        /// dipakai, dan JSON-nya disimpan di `cadangan-json/`.
        public var newer = 0
    }

    /// Datanya sudah masuk database, tetapi tidak semua file lamanya bisa dipindah.
    public struct BackupError: LocalizedError {
        public let result: ImportResult

        public var errorDescription: String? {
            "Pekerjaan lama sudah masuk, tetapi file lamanya belum bisa dipindah ke cadangan."
        }
    }

    private struct IncompleteImport: LocalizedError {
        var errorDescription: String? { "Pekerjaan lama tidak bisa dipindah dengan utuh." }
    }

    /// Memasukkan JSON lama di `directory` ke database; yang sudah ada di database menang. Setelah
    /// tersimpan, file yang terbaca dipindah ke `cadangan-json/`. Kalau memindahnya gagal, `BackupError`
    /// dilempar dan pemanggilan berikutnya memindahkan sisanya.
    /// File yang rusak dihitung di setiap pemanggilan. Nil kalau tidak ada yang terbaca maupun yang rusak.
    public func importLegacy(from directory: URL) throws -> ImportResult? {
        let old = JobStore(directory: directory).load()
        guard !old.readFiles.isEmpty || old.unreadable > 0 else { return nil }
        let result = try queue.write { try Self.add(old, to: $0) }
        do { try Self.backUp(old.readFiles, in: directory) } catch { throw BackupError(result: result) }
        return result
    }

    /// Melempar kalau ada yang tidak tersimpan utuh, supaya seluruh transaksinya batal.
    private static func add(_ old: JobStore.Contents, to db: Database) throws -> ImportResult {
        for folder in old.folders {
            try db.execute(sql: """
                INSERT INTO project (path, name, position)
                VALUES (?, ?, (SELECT IFNULL(MAX(position) + 1, 0) FROM project))
                ON CONFLICT DO NOTHING
                """, arguments: [folder.path, folder.name])
        }
        var ids: [String] = []
        var added: [SavedJob] = []
        var newer = 0
        for job in old.jobs {
            let id = try job.parts().id.uuidString
            ids.append(id)
            if let row = try Row.fetchOne(db, sql: "SELECT * FROM job WHERE id = ?", arguments: [id]) {
                if try isNewer(job, than: try? Self.job(row, in: db)) { newer += 1 }
                continue
            }
            try write(job, to: db)
            added.append(job)
        }

        // Baris lama yang rusak cukup ada; hanya yang baru dimasukkan yang harus bisa disusun ulang.
        let paths = try Set(String.fetchAll(db, sql: "SELECT path FROM project"))
        let present = try Set(String.fetchAll(db, sql: "SELECT id FROM job"))
        let rebuilt = try Set(state(in: db).jobs.map(content))
        guard old.folders.allSatisfy({ paths.contains($0.path) }), ids.allSatisfy(present.contains),
              try added.allSatisfy({ rebuilt.contains(try content($0)) })
        else { throw IncompleteImport() }
        return ImportResult(jobs: added.count, unreadable: old.unreadable, newer: newer)
    }

    /// `stored` nil berarti barisnya rusak dan tidak bisa dibandingkan, jadi JSON-nya dianggap lebih baru.
    /// Nail lama memperbarui waktu simpan saat ditutup, jadi waktu saja belum berarti isinya berubah.
    private static func isNewer(_ job: SavedJob, than stored: SavedJob?) throws -> Bool {
        guard var stored else { return true }
        guard job.savedAt > stored.savedAt else { return false }
        stored.savedAt = job.savedAt
        return try content(job) != content(stored)
    }

    /// Isi satu pekerjaan dalam bentuk yang bisa dibandingkan. `active` adalah Set, jadi urutannya
    /// di JSON tidak tetap.
    private static func content(_ job: SavedJob) throws -> Data {
        let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(job))
        guard var object = json as? [String: Any] else { throw IncompleteImport() }
        object["active"] = (object["active"] as? [String])?.sorted()
        return try JSONSerialization.data(withJSONObject: object, options: .sortedKeys)
    }

    /// Memindahkan `files` ke `cadangan-json/` dengan susunan folder yang sama, tanpa menimpa apa pun.
    private static func backUp(_ files: [URL], in directory: URL) throws {
        let manager = FileManager.default
        let backup = directory.appendingPathComponent("cadangan-json")
        for file in files {
            let folder = file.pathComponents.dropFirst(directory.pathComponents.count).dropLast()
                .reduce(backup) { $0.appendingPathComponent($1) }
            // Isinya percakapan pemilik, jadi sama tertutupnya dengan aslinya.
            for url in [backup, folder] {
                try manager.createDirectory(at: url, withIntermediateDirectories: true,
                                            attributes: [.posixPermissions: 0o700])
            }
            let name = file.deletingPathExtension().lastPathComponent
            var target = folder.appendingPathComponent(file.lastPathComponent)
            var number = 2
            while manager.fileExists(atPath: target.path) {
                target = folder.appendingPathComponent("\(name) \(number).\(file.pathExtension)")
                number += 1
            }
            try manager.moveItem(at: file, to: target)
        }
    }
}
