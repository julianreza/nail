import Foundation
import GRDB
import NailCore
import Testing
@testable import NailStore

private let fileName = "nail.sqlite"

@Suite struct NailDatabaseTests {
    @MainActor @Test func everythingSurvivesReopening() async throws {
        let state = try TempFolder(), project = try TempFolder()
        let runner = await sampleRunner(folder: project.url)
        let folder = ProjectFolder(name: "kasir", path: project.url.path)
        let changes = WorkflowChanges(library: [], base: Workflow.builtIns)
        do {
            let database = try NailDatabase(directory: state.url)
            try database.save([folder]); try database.save(runner.saved); try database.save(changes)
        }
        let loaded = try NailDatabase(directory: state.url).load()
        #expect(loaded.folders == [folder] && loaded.workflows == changes && loaded.unreadable == 0)
        let job = JobRunner(saved: try #require(loaded.jobs.first), adapters: [:], slots: AgentSlots(),
                            operations: FakeOperations())
        #expect(job.id == runner.id && job.job.documents == runner.job.documents && job.job.tickets == runner.job.tickets)
        #expect(job.records == runner.records && job.files == runner.files)
    }

    @Test func newDatabaseHasNoWorkflows() throws {
        let state = try TempFolder()
        let loaded = try NailDatabase(directory: state.url).load()
        #expect(loaded.workflows == nil)
        #expect(loaded.folders.isEmpty && loaded.jobs.isEmpty && loaded.unreadable == 0)
    }

    @Test func profileSurvivesReopening() throws {
        let state = try TempFolder()
        var profile = ProjectProfile(setup: "npm ci", test: "npm test", copiedFiles: [".env"], testsOneByOne: true)
        do {
            let database = try NailDatabase(directory: state.url)
            #expect(try database.profile(for: "/kasir") == nil)
            try database.save(profile, for: "/kasir")
            profile.sites = ["example.com"]
            try database.save(profile, for: "/kasir")
        }
        let database = try NailDatabase(directory: state.url)
        #expect(try database.profile(for: "/kasir") == profile && database.profile(for: "/lain") == nil)
    }

    @MainActor @Test func versionTwoDatabaseOpens() async throws {
        let state = try TempFolder(), project = try TempFolder()
        let runner = await sampleRunner(folder: project.url), folder = ProjectFolder(name: "kasir", path: "/kasir")
        do {
            let queue = try DatabaseQueue(path: state.url.appendingPathComponent(fileName).path)
            try Schema.migrator.migrate(queue, upTo: "v2")
            try await queue.write { [saved = runner.saved] db in
                try NailDatabase.write(saved, to: db)
                try NailDatabase.write([folder], to: db)
            }
        }
        let database = try NailDatabase(directory: state.url), loaded = try database.load()
        #expect(try loaded.folders == [folder] && loaded.jobs.map { try $0.parts().id } == [runner.id] && loaded.unreadable == 0)
        #expect(try database.processes().isEmpty)
    }

    @Test func processesAreForgotten() throws {
        let state = try TempFolder()
        let first = ProcessMark(pid: 7, startedAt: Date(timeIntervalSinceReferenceDate: 100.25), marker: "a")
        // Nomor yang sama dipakai ulang oleh proses lain.
        let second = ProcessMark(pid: 7, startedAt: Date(timeIntervalSinceReferenceDate: 200))
        do {
            let database = try NailDatabase(directory: state.url)
            for mark in [first, second, first] { try database.remember(mark) }
        }
        let database = try NailDatabase(directory: state.url)
        #expect(try Set(database.processes()) == [first, second])
        try database.forget(first)
        #expect(try database.processes() == [second])
    }

    @Test func projectsKeepTheirOrderAndRemovedOnesGo() throws {
        let state = try TempFolder()
        let database = try NailDatabase(directory: state.url)
        let a = ProjectFolder(name: "a", path: "/a"), b = ProjectFolder(name: "b", path: "/b")
        try database.save([a, b])
        try database.save([b, a])
        #expect(try database.load().folders == [b, a])
        try database.save([a])
        #expect(try database.load().folders == [a])
    }

    @MainActor @Test func removedCommentIsRemovedFromDisk() async throws {
        let state = try TempFolder(), project = try TempFolder()
        let runner = await sampleRunner(folder: project.url)
        #expect(runner.comment(onTicket: runner.job.tickets[0], text: "Gabung"))
        let database = try NailDatabase(directory: state.url)
        try database.save(runner.saved)
        #expect(try NailDatabase(directory: state.url).load().jobs.first?.parts().comments.count == 1)
        runner.removeTicketComment(try #require(runner.ticketComments.first).id)
        try database.save(runner.saved)
        let loaded = try #require(try NailDatabase(directory: state.url).load().jobs.first)
        let job = JobRunner(saved: loaded, adapters: [:], slots: AgentSlots(), operations: FakeOperations())
        #expect(job.ticketComments.isEmpty)
    }

    @MainActor @Test func unchangedJobWritesNoRows() async throws {
        let state = try TempFolder(), project = try TempFolder()
        let saved = await sampleRunner(folder: project.url).saved
        let database = try NailDatabase(directory: state.url)
        func changes() async throws -> Int { try await database.queue.read { $0.totalChangesCount } }
        try database.save(saved)
        let first = try await changes()
        try database.save(saved)
        let second = try await changes()
        #expect(second - first <= 1)
    }

    @MainActor @Test(arguments: [
        "UPDATE job SET body = 'rusak'",
        "UPDATE job SET savedAt = 'rusak'",
        "UPDATE message SET id = 'rusak' || rowid",
        "UPDATE message SET position = 'rusak'",
        "UPDATE document SET text = x'ff'",
        "UPDATE run SET body = 'rusak'",
        "UPDATE run SET start = 'rusak'",
    ])
    func brokenJobIsSkippedNotDeleted(damage: String) async throws {
        let state = try TempFolder(), project = try TempFolder()
        let good = await sampleRunner(folder: project.url), bad = await sampleRunner(folder: project.url)
        let database = try NailDatabase(directory: state.url)
        try database.save(good.saved)
        try database.save(bad.saved)
        let column = damage.hasPrefix("UPDATE job ") ? "id" : "jobID"
        let id = bad.id.uuidString
        try await database.queue.write { try $0.execute(sql: "\(damage) WHERE \(column) = ?", arguments: [id]) }

        let loaded = try database.load()
        #expect(loaded.jobs.count == 1 && loaded.unreadable == 1)
        #expect(try await database.queue.read { try Int.fetchOne($0, sql: "SELECT COUNT(*) FROM job") } == 2)
    }

    @MainActor @Test func changedRowsAreRewritten() async throws {
        let state = try TempFolder(), project = try TempFolder()
        let runner = await sampleRunner(folder: project.url)
        let database = try NailDatabase(directory: state.url)
        try database.save(runner.saved)
        runner.send(.documentEdited(stageID: "spec", text: "# Spec baru"))
        try database.save(runner.saved)
        let loaded = try #require(try database.load().jobs.first).parts()
        #expect(loaded.documents == runner.job.documents && loaded.documents["spec"] == "# Spec baru")
        #expect(try loaded.messages.count == runner.saved.parts().messages.count)
    }

    @Test func brokenProjectAndWorkflowsAreSkipped() throws {
        let state = try TempFolder()
        let database = try NailDatabase(directory: state.url)
        try database.save([ProjectFolder(name: "a", path: "/a"), ProjectFolder(name: "b", path: "/b")])
        try database.save(WorkflowChanges(library: [], base: Workflow.builtIns))
        try database.queue.write { db in
            try db.execute(sql: "UPDATE project SET name = x'ff' WHERE path = '/a'")
            try db.execute(sql: "UPDATE workflowChanges SET body = 'rusak'")
        }
        let loaded = try database.load()
        #expect(loaded.folders.map(\.name) == ["b"] && loaded.workflows == nil && loaded.unreadable == 2)
    }

    @Test func savingKeepsDamagedProjectAndWorkflows() throws {
        let state = try TempFolder()
        let database = try NailDatabase(directory: state.url)
        let a = ProjectFolder(name: "a", path: "/a"), b = ProjectFolder(name: "b", path: "/b")
        let changes = WorkflowChanges(library: [], base: Workflow.builtIns)
        func copies() throws -> [String] {
            try FileManager.default.contentsOfDirectory(atPath: state.url.path).filter { $0.hasPrefix("alur-rusak") }.sorted()
        }
        func copy(_ name: String) throws -> Data { try Data(contentsOf: state.url.appendingPathComponent(name)) }
        func damage(_ bytes: Data) throws {
            try database.queue.write { try $0.execute(sql: "UPDATE workflowChanges SET body = ?", arguments: [bytes]) }
        }

        try database.save([a, b])
        try database.save(changes)
        try database.save(changes)
        #expect(try copies().isEmpty)

        try database.queue.write { try $0.execute(sql: "UPDATE project SET name = x'ff' WHERE path = '/a'") }
        let first = Data([0x7b, 0xff, 0x00, 0x01]), second = Data("rusak lagi".utf8)
        try damage(first)
        try database.save([b])
        try database.save(changes)
        #expect(try database.queue.read { try String.fetchAll($0, sql: "SELECT path FROM project ORDER BY path") }
            == ["/a", "/b"])
        #expect(try copies() == ["alur-rusak.json"])
        #expect(try copy("alur-rusak.json") == first)
        #expect(try database.load().workflows == changes && database.load().folders == [b])

        try damage(second)
        try database.save(changes)
        #expect(try copies() == ["alur-rusak 2.json", "alur-rusak.json"])
        #expect(try copy("alur-rusak.json") == first && copy("alur-rusak 2.json") == second)

        // Folder dengan path sama menggantikan baris yang rusak.
        try database.save([a, b])
        #expect(try database.load().folders == [a, b] && database.load().unreadable == 0)
    }

    @Test func damagedWorkflowsStayWhenTheCopyFails() throws {
        let state = try TempFolder()
        let database = try NailDatabase(directory: state.url)
        let changes = WorkflowChanges(library: [], base: Workflow.builtIns)
        try database.save(changes)
        try database.queue.write { try $0.execute(sql: "UPDATE workflowChanges SET body = 'rusak'") }
        // Tautan yang menunjuk ke mana-mana tidak bisa ditulisi.
        try FileManager.default.createSymbolicLink(atPath: state.url.appendingPathComponent("alur-rusak.json").path,
                                                   withDestinationPath: "/tidak/ada/alur.json")
        #expect(throws: (any Error).self) { try database.save(changes) }
        #expect(try database.queue.read { try String.fetchOne($0, sql: "SELECT body FROM workflowChanges") } == "rusak")
    }

    private static let team = {
        var roles = Role.builtIns
        roles[4].way = "Coba dua kali."
        return TeamChanges(library: roles, base: Role.builtIns)
    }()

    @Test func teamSurvivesReopening() throws {
        let state = try TempFolder()
        do {
            let database = try NailDatabase(directory: state.url)
            #expect(try database.load().team == nil && database.load().isTeamSaved == false)
            try database.save(Self.team)
        }
        let loaded = try NailDatabase(directory: state.url).load()
        #expect(loaded.team == Self.team && loaded.isTeamSaved && loaded.unreadable == 0)
        #expect(loaded.team?.library(base: Role.builtIns)[4].way == "Coba dua kali.")
    }

    @Test func versionThreeDatabaseHasNoTeamYet() throws {
        let state = try TempFolder()
        let body = #"{"changed":[],"deleted":["matangkan-ide"],"order":["fitur-baru"]}"#
        do {
            let queue = try DatabaseQueue(path: state.url.appendingPathComponent(fileName).path)
            try Schema.migrator.migrate(queue, upTo: "v3")
            try queue.write { try $0.execute(sql: "INSERT INTO workflowChanges (id, body) VALUES (1, ?)", arguments: [body]) }
        }
        let loaded = try NailDatabase(directory: state.url).load()
        #expect(loaded.workflows?.deleted == ["matangkan-ide"] && !loaded.isTeamSaved && loaded.unreadable == 0)
    }

    @Test func damagedTeamIsKeptAside() throws {
        let state = try TempFolder()
        let database = try NailDatabase(directory: state.url)
        try database.save(Self.team)
        try database.queue.write { try $0.execute(sql: "UPDATE team SET body = 'rusak'") }
        let loaded = try database.load()
        #expect(loaded.team == nil && loaded.isTeamSaved && loaded.unreadable == 1)
        try database.save(Self.team)
        #expect(try String(contentsOf: state.url.appendingPathComponent("tim-rusak.json"), encoding: .utf8) == "rusak")
        #expect(try database.load().team == Self.team)
    }

    @Test func firstTeamAndWorkflowsAreSavedTogether() throws {
        let state = try TempFolder()
        let database = try NailDatabase(directory: state.url)
        let old = WorkflowChanges(library: Workflow.builtIns, base: Workflow.builtIns)
        let new = WorkflowChanges(library: [], base: Workflow.builtIns)
        try database.save(old)
        try database.queue.write {
            try $0.execute(sql: "CREATE TRIGGER tolak BEFORE INSERT ON team BEGIN SELECT RAISE(ABORT, 'ditolak'); END")
        }
        #expect(throws: (any Error).self) { try database.saveFirstTeam(Self.team, workflows: new) }
        #expect(try database.load().workflows == old && !database.load().isTeamSaved)
        try database.queue.write { try $0.execute(sql: "DROP TRIGGER tolak") }
        try database.saveFirstTeam(Self.team, workflows: nil)
        #expect(try database.load().workflows == old && database.load().team == Self.team)
        try database.saveFirstTeam(Self.team, workflows: new)
        #expect(try database.load().workflows == new)
    }

    @Test func damagedFileIsLeftAlone() throws {
        let state = try TempFolder()
        let file = state.url.appendingPathComponent(fileName)
        let garbage = Data(String(repeating: "ini bukan database\n", count: 100).utf8)
        try garbage.write(to: file)
        #expect(throws: DatabaseError.self) { try NailDatabase(directory: state.url) }
        #expect(try Data(contentsOf: file) == garbage)
        #expect(try FileManager.default.contentsOfDirectory(atPath: state.url.path) == [fileName])
    }

    @Test func newerDatabaseIsRefused() throws {
        let state = try TempFolder()
        do {
            let database = try NailDatabase(directory: state.url)
            try database.queue.write { try $0.execute(sql: "INSERT INTO grdb_migrations (identifier) VALUES ('v999')") }
        }
        let file = state.url.appendingPathComponent(fileName)
        let before = try Data(contentsOf: file)
        let error = #expect(throws: NailDatabase.OpenError.self) { try NailDatabase(directory: state.url) }
        #expect(error?.errorDescription == "Data ini dibuat Nail yang lebih baru.")
        #expect(try Data(contentsOf: file) == before)
    }

    @Test func folderIsPrivate() throws {
        let state = try TempFolder()
        let directory = state.url.appendingPathComponent("Nail")
        _ = try NailDatabase(directory: directory)
        let permissions = try FileManager.default.attributesOfItem(atPath: directory.path)[.posixPermissions] as? Int
        #expect(permissions == 0o700)
    }
}
