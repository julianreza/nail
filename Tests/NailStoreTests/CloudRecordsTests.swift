import Foundation
import GRDB
import NailCore
import Testing
@testable import NailStore

private let kasir = ProjectFolder(name: "kasir", path: "/kasir"), toko = ProjectFolder(name: "toko", path: "/toko")

private func row(_ key: String, _ hash: String, table: String = "messages") -> UploadedRow {
    UploadedRow(table: table, key: key, jobID: "J1", hash: hash)
}

@Suite struct CloudRecordsTests {
    @MainActor @Test func oldDatabaseGetsProjectIDsAndKeepsItsData() async throws {
        let state = try TempFolder(), project = try TempFolder()
        let saved = await sampleRunner(folder: project.url).saved
        do {
            let queue = try DatabaseQueue(path: state.url.appendingPathComponent("nail.sqlite").path)
            try Schema.migrator.migrate(queue, upTo: "v1")
            try await queue.write { db in
                try NailDatabase.write([kasir, toko], to: db)
                try NailDatabase.write(saved, to: db)
            }
        }
        var ids: [String: UUID] = [:]
        do {
            let database = try NailDatabase(directory: state.url)
            let source = try database.cloudSource()
            ids = source.projectIDs
            #expect(source.state.folders == [kasir, toko] && source.state.unreadable == 0)
            #expect(source.damagedJobs.isEmpty)
            let old = try saved.parts(), new = try #require(source.state.jobs.first).parts()
            #expect(new.id == old.id && new.body == old.body && new.documents == old.documents && new.savedAt == old.savedAt)
            #expect(new.messages.count == old.messages.count && new.runs.count == old.runs.count)
            #expect(Set(ids.keys) == ["/kasir", "/toko"] && Set(ids.values).count == 2)

            // Urutan dan nama yang berubah tidak mengganti id-nya.
            try database.save([toko, ProjectFolder(name: "kasir baru", path: "/kasir")])
            #expect(try database.cloudSource().projectIDs == ids)
        }
        #expect(try NailDatabase(directory: state.url).cloudSource().projectIDs == ids)
    }

    @Test func newProjectGetsAnID() throws {
        let state = try TempFolder()
        let database = try NailDatabase(directory: state.url)
        try database.save([kasir])
        let first = try #require(try database.cloudSource().projectIDs["/kasir"])
        try database.save([kasir, toko])
        let ids = try database.cloudSource().projectIDs
        #expect(ids.count == 2 && ids["/kasir"] == first && ids["/toko"] != nil && ids["/toko"] != first)
    }

    @MainActor @Test func damagedJobIsNamed() async throws {
        let state = try TempFolder(), project = try TempFolder()
        let good = await sampleRunner(folder: project.url), bad = await sampleRunner(folder: project.url)
        let database = try NailDatabase(directory: state.url)
        try database.save(good.saved)
        try database.save(bad.saved)
        let id = bad.id.uuidString
        try await database.queue.write {
            try $0.execute(sql: "UPDATE job SET body = 'rusak' WHERE id = ?", arguments: [id])
        }
        let source = try database.cloudSource()
        #expect(source.damagedJobs == [bad.id])
        #expect(try source.state.jobs.map { try $0.parts().id } == [good.id])
    }

    @Test func uploadsBelongToOneAccount() throws {
        let state = try TempFolder()
        let database = try NailDatabase(directory: state.url)
        #expect(try database.uploaded(account: "a") == nil)
        try database.startUpload(account: "a", isFullyMarked: false)
        #expect(try database.uploaded(account: "a") == [])
        #expect(try !database.isFullyMarked(account: "a"))
        #expect(try database.uploaded(account: "b") == nil)

        try database.recordUploaded([row("1", "x")], removed: [])
        try database.startUpload(account: "b", isFullyMarked: true)
        #expect(try database.uploaded(account: "a") == nil)
        #expect(try database.uploaded(account: "b") == [])
        #expect(try database.isFullyMarked(account: "b") && !database.isFullyMarked(account: "a"))
        try database.forgetUploads()
        #expect(try !database.isFullyMarked(account: "b"))
    }

    @Test func uploadedRowsAreReplacedRemovedAndForgotten() throws {
        let state = try TempFolder()
        do {
            let database = try NailDatabase(directory: state.url)
            try database.startUpload(account: "a", isFullyMarked: true)
            try database.recordUploaded([row("1", "x"), row("2", "x"), row("1", "x", table: "runs")], removed: [])
            try database.recordUploaded([row("1", "y")], removed: [row("2", "x")])
        }
        let database = try NailDatabase(directory: state.url)
        #expect(try database.uploaded(account: "a") == [row("1", "y"), row("1", "x", table: "runs")])
        try database.forgetUploads()
        #expect(try database.uploaded(account: "a") == nil)
    }
}
