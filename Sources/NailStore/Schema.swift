import GRDB

/// Perubahan bentuk database dicatat sebagai migrasi baru; yang sudah dirilis tidak diubah.
enum Schema {
    static var migrator: DatabaseMigrator {
        var migrator = DatabaseMigrator()
        migrator.registerMigration("v1") { db in
            try db.create(table: "project") { t in
                t.primaryKey("path", .text)
                t.column("name", .text).notNull()
                t.column("position", .integer).notNull()
            }
            try db.create(table: "job") { t in
                t.primaryKey("id", .text)
                t.column("title", .text).notNull()
                t.column("folder", .text)
                t.column("createdAt", .double).notNull()
                t.column("savedAt", .double).notNull()
                t.column("body", .blob).notNull()
            }
            /// Baris milik satu pekerjaan ikut hilang bersama pekerjaannya.
            func jobID(_ t: TableDefinition) {
                t.column("jobID", .text).notNull().references("job", onDelete: .cascade)
            }
            try db.create(table: "message") { t in
                jobID(t)
                t.column("id", .text).notNull()
                t.column("stageID", .text).notNull()
                t.column("position", .integer).notNull()
                t.column("fromOwner", .boolean).notNull()
                t.column("text", .text).notNull()
                t.primaryKey(["jobID", "id"])
            }
            try db.create(table: "document") { t in
                jobID(t)
                t.column("stageID", .text).notNull()
                t.column("text", .text).notNull()
                t.primaryKey(["jobID", "stageID"])
            }
            try db.create(table: "comment") { t in
                jobID(t)
                t.column("id", .text).notNull()
                t.column("kind", .text).notNull()
                t.column("stageID", .text)
                t.column("position", .integer).notNull()
                t.column("body", .blob).notNull()
                t.primaryKey(["jobID", "id"])
            }
            try db.create(table: "run") { t in
                jobID(t)
                t.column("id", .text).notNull()
                t.column("position", .integer).notNull()
                t.column("start", .double).notNull()
                t.column("end", .double)
                t.column("body", .blob).notNull()
                t.primaryKey(["jobID", "id"])
            }
            try db.create(table: "workflowChanges") { t in
                t.primaryKey("id", .integer).check { $0 == 1 }
                t.column("body", .blob).notNull()
            }
        }
        migrator.registerMigration("v2") { db in
            try db.alter(table: "project") { t in
                t.add(column: "cloudID", .text)
            }
            // Tidak merujuk ke `job`: pekerjaan yang sudah dihapus masih harus ditandai terhapus di server.
            try db.create(table: "uploaded") { t in
                t.column("tableName", .text).notNull()
                t.column("key", .text).notNull()
                t.column("jobID", .text).notNull()
                t.column("hash", .text).notNull()
                t.primaryKey(["tableName", "key"])
            }
            try db.create(table: "cloudAccount") { t in
                t.primaryKey("id", .integer).check { $0 == 1 }
                t.column("account", .text).notNull()
                // False kalau data rusak membuat sebagian baris lama di server belum ditandai terhapus.
                t.column("isFullyMarked", .boolean).notNull()
            }
        }
        migrator.registerMigration("v3") { db in
            // Tidak merujuk ke `project`: profil tetap ada kalau project dikeluarkan dari daftar lalu dimasukkan lagi.
            try db.create(table: "profile") { t in
                t.primaryKey("path", .text)
                t.column("body", .blob).notNull()
            }
            try db.create(table: "process") { t in
                t.column("pid", .integer).notNull()
                t.column("startedAt", .double).notNull()
                t.column("marker", .text)
                t.primaryKey(["pid", "startedAt"])
            }
        }
        migrator.registerMigration("v4") { db in
            try db.create(table: "team") { t in
                t.primaryKey("id", .integer).check { $0 == 1 }
                t.column("body", .blob).notNull()
            }
        }
        return migrator
    }
}
