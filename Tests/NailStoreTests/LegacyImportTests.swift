import Foundation
import GRDB
import Testing
@testable import NailCore
@testable import NailStore

private func exists(_ path: String, in folder: TempFolder) -> Bool {
    FileManager.default.fileExists(atPath: folder.url.appendingPathComponent(path).path)
}

private func writeJSON(_ value: some Encodable, _ path: String, in folder: TempFolder) throws {
    let url = folder.url.appendingPathComponent(path)
    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try JSONEncoder().encode(value).write(to: url)
}

private func path(_ job: SavedJob) -> String { "jobs/\(job.job.id.uuidString).json" }

/// Seluruh isi pekerjaan, termasuk waktu simpannya.
private func expectSame(_ a: SavedJob, _ b: SavedJob) throws {
    let a = try a.parts(), b = try b.parts()
    #expect(a.id == b.id && a.title == b.title && a.folder == b.folder)
    #expect(a.createdAt == b.createdAt && a.savedAt == b.savedAt && a.body == b.body)
    #expect(a.messages == b.messages && a.documents == b.documents)
    #expect(a.comments == b.comments && a.runs == b.runs)
}

/// Dua pekerjaan dan satu project dalam bentuk lama.
@MainActor private func oldState(in state: TempFolder, project: TempFolder) async throws
    -> (folder: ProjectFolder, jobs: [SavedJob]) {
    let folder = ProjectFolder(name: "kasir", path: project.url.path)
    let jobs = [await sampleRunner(folder: project.url).saved, await sampleRunner(folder: project.url).saved]
    try writeJSON([folder], "projects.json", in: state)
    for job in jobs { try writeJSON(job, path(job), in: state) }
    return (folder, jobs)
}

private func rowCounts(_ database: NailDatabase) throws -> [Int] {
    try database.queue.read { db in
        try ["project", "job", "message", "document", "run"].map {
            try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM \($0)") ?? -1
        }
    }
}

@Suite struct LegacyImportTests {
    @MainActor @Test func oldJobsMoveOver() async throws {
        let state = try TempFolder(), project = try TempFolder()
        let old = try await oldState(in: state, project: project)
        do {
            let result = try NailDatabase(directory: state.url).importLegacy(from: state.url)
            #expect(result == .init(jobs: 2, unreadable: 0))
        }
        let loaded = try NailDatabase(directory: state.url).load()
        #expect(loaded.folders == [old.folder] && loaded.jobs.count == 2 && loaded.unreadable == 0)
        for job in old.jobs {
            try expectSame(try #require(loaded.jobs.first { $0.job.id == job.job.id }), job)
        }
        for file in ["projects.json"] + old.jobs.map(path) {
            #expect(!exists(file, in: state))
            #expect(exists("cadangan-json/\(file)", in: state))
        }
        for folder in ["cadangan-json", "cadangan-json/jobs"] {
            let attributes = try FileManager.default.attributesOfItem(atPath: state.url.appendingPathComponent(folder).path)
            #expect(attributes[.posixPermissions] as? Int == 0o700)
        }
    }

    @MainActor @Test func importingAgainAddsNothing() async throws {
        let state = try TempFolder(), project = try TempFolder()
        let old = try await oldState(in: state, project: project)
        let database = try NailDatabase(directory: state.url)
        _ = try database.importLegacy(from: state.url)
        let files = ["projects.json"] + old.jobs.map(path)
        for file in files {
            try FileManager.default.copyItem(at: state.url.appendingPathComponent("cadangan-json/\(file)"),
                                             to: state.url.appendingPathComponent(file))
        }
        var changed = old.jobs[0]
        changed.job.title = "Judul baru"
        try database.save(changed)
        let renamed = ProjectFolder(name: "toko", path: old.folder.path)
        try database.save([renamed])

        #expect(try database.importLegacy(from: state.url) == .init(jobs: 0, unreadable: 0))
        let loaded = try database.load()
        #expect(loaded.jobs.count == 2 && loaded.folders == [renamed])
        #expect(loaded.jobs.first { $0.job.id == changed.job.id }?.job.title == "Judul baru")
        for file in files {
            #expect(!exists(file, in: state))
            #expect(exists("cadangan-json/\(file)", in: state))
            #expect(exists("cadangan-json/\(file.dropLast(5)) 2.json", in: state))
        }
    }

    @MainActor @Test func damagedFilesStayInPlace() async throws {
        let state = try TempFolder(), project = try TempFolder()
        let job = await sampleRunner(folder: project.url).saved
        try writeJSON(job, path(job), in: state)
        let broken = state.url.appendingPathComponent("jobs/x.json")
        try Data("rusak".utf8).write(to: broken)
        try Data("rusak juga".utf8).write(to: state.url.appendingPathComponent("projects.json"))
        let database = try NailDatabase(directory: state.url)
        #expect(try database.importLegacy(from: state.url) == .init(jobs: 1, unreadable: 2))
        #expect(try database.load().jobs.count == 1)
        #expect(try String(contentsOf: broken, encoding: .utf8) == "rusak")
        #expect(exists("projects.json", in: state) && !exists("cadangan-json/projects.json", in: state))
        #expect(!exists("cadangan-json/jobs/x.json", in: state))

        // Dibuka lagi: yang rusak tetap dilaporkan.
        #expect(try database.importLegacy(from: state.url) == .init(jobs: 0, unreadable: 2))
        #expect(try database.load().jobs.count == 1)
    }

    @Test func onlyDamagedFilesAreStillReported() throws {
        let state = try TempFolder()
        let broken = state.url.appendingPathComponent("jobs/x.json")
        try FileManager.default.createDirectory(at: broken.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("rusak".utf8).write(to: broken)
        let database = try NailDatabase(directory: state.url)
        #expect(try database.importLegacy(from: state.url) == .init(jobs: 0, unreadable: 1))
        #expect(exists("jobs/x.json", in: state) && !exists("cadangan-json", in: state))
    }

    @MainActor @Test func unlistableJobsFolderIsReported() async throws {
        let state = try TempFolder(), project = try TempFolder()
        let job = await sampleRunner(folder: project.url).saved
        try writeJSON(job, path(job), in: state)
        let jobs = state.url.appendingPathComponent("jobs").path
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: jobs)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: jobs) }
        let database = try NailDatabase(directory: state.url)
        #expect(try database.importLegacy(from: state.url) == .init(jobs: 0, unreadable: 1))
        #expect(!exists("cadangan-json", in: state))
    }

    /// `active` adalah Set, jadi urutannya di JSON yang dibaca dan yang disusun ulang bisa berbeda.
    @MainActor @Test func jobWithSeveralActiveStagesMovesOver() async throws {
        let state = try TempFolder(), project = try TempFolder()
        let s = await sampleRunner(folder: project.url).saved
        let job = SavedJob(job: s.job, createdAt: s.createdAt, savedAt: s.savedAt, chats: s.chats, drafts: s.drafts,
                           questions: s.questions, designComments: s.designComments,
                           ticketComments: s.ticketComments, documentComments: s.documentComments,
                           sessions: s.sessions, records: s.records, files: s.files,
                           active: Set((1...12).map { "tahap-\($0)" }))
        try writeJSON(job, path(job), in: state)
        let database = try NailDatabase(directory: state.url)
        #expect(try database.importLegacy(from: state.url) == .init(jobs: 1, unreadable: 0))
        #expect(try database.load().jobs.first?.active == job.active)
    }

    @MainActor @Test(arguments: [
        // Ditolak di tengah jalan.
        "CREATE TRIGGER t BEFORE INSERT ON job WHEN (SELECT COUNT(*) FROM job) = 1 BEGIN SELECT RAISE(ABORT, 'tolak'); END",
        // Hilang tanpa error.
        "CREATE TRIGGER t BEFORE INSERT ON project BEGIN SELECT RAISE(IGNORE); END",
        // Tersimpan, tetapi isinya berubah.
        "CREATE TRIGGER t AFTER INSERT ON message BEGIN UPDATE message SET text = 'lain' WHERE rowid = NEW.rowid; END",
    ])
    func failedImportChangesNothing(sabotage: String) async throws {
        let state = try TempFolder(), project = try TempFolder()
        let old = try await oldState(in: state, project: project)
        let database = try NailDatabase(directory: state.url)
        try await database.queue.write { try $0.execute(sql: sabotage) }
        #expect(throws: (any Error).self) { try database.importLegacy(from: state.url) }
        #expect(try rowCounts(database) == [0, 0, 0, 0, 0])
        for file in ["projects.json"] + old.jobs.map(path) { #expect(exists(file, in: state)) }
        #expect(!exists("cadangan-json", in: state))
    }

    @MainActor @Test func damagedRowDoesNotBlockTheImport() async throws {
        let state = try TempFolder(), project = try TempFolder()
        let old = try await oldState(in: state, project: project)
        let database = try NailDatabase(directory: state.url)
        try database.save([ProjectFolder(name: "a", path: "/a")])
        try database.save(old.jobs[0])
        try await database.queue.write { try $0.execute(sql: "UPDATE job SET body = 'rusak'") }
        #expect(try database.importLegacy(from: state.url) == .init(jobs: 1, unreadable: 0, newer: 1))
        let loaded = try database.load()
        #expect(loaded.jobs.map(\.job.id) == [old.jobs[1].job.id] && loaded.unreadable == 1)
        #expect(loaded.folders.map(\.path) == ["/a", old.folder.path])
    }

    /// Nail bisa gagal atau mati setelah data masuk tetapi sebelum semua JSON dipindah.
    @MainActor @Test func failedMoveIsFinishedNextTime() async throws {
        let state = try TempFolder(), project = try TempFolder()
        let old = try await oldState(in: state, project: project)
        let files = old.jobs.map(path).sorted()
        let stuck = state.url.appendingPathComponent(files[1]).path
        try FileManager.default.setAttributes([.immutable: true], ofItemAtPath: stuck)
        defer { try? FileManager.default.setAttributes([.immutable: false], ofItemAtPath: stuck) }
        let database = try NailDatabase(directory: state.url)

        let error = #expect(throws: NailDatabase.BackupError.self) { try database.importLegacy(from: state.url) }
        #expect(error?.result == .init(jobs: 2, unreadable: 0))
        #expect(try rowCounts(database)[0...1] == [1, 2])
        #expect(exists(files[1], in: state) && !exists("cadangan-json/\(files[1])", in: state))
        #expect(!exists(files[0], in: state) && exists("cadangan-json/\(files[0])", in: state))
        let before = try rowCounts(database)

        try FileManager.default.setAttributes([.immutable: false], ofItemAtPath: stuck)
        #expect(try database.importLegacy(from: state.url) == .init(jobs: 0, unreadable: 0))
        #expect(try rowCounts(database) == before)
        #expect(!exists(files[1], in: state) && exists("cadangan-json/\(files[1])", in: state))
        #expect(try database.importLegacy(from: state.url) == nil)
    }

    /// Nail lama yang masih dipakai menulis JSON untuk pekerjaan yang sudah ada di database.
    @MainActor @Test(arguments: [
        (seconds: 60.0, title: "Judul lama", damaged: false, newer: 1),
        (seconds: 60.0, title: nil, damaged: false, newer: 0),
        (seconds: 0.0, title: nil, damaged: false, newer: 0),
        (seconds: 0.0, title: "Judul lama", damaged: false, newer: 0),
        (seconds: -60.0, title: "Judul lama", damaged: false, newer: 0),
        // Yang rusak tidak bisa dibandingkan, jadi waktunya tidak dipakai.
        (seconds: -60.0, title: nil, damaged: true, newer: 1),
    ])
    func newerFileIsCountedNotMerged(seconds: Double, title: String?, damaged: Bool, newer: Int) async throws {
        let state = try TempFolder(), project = try TempFolder()
        var job = await sampleRunner(folder: project.url).saved
        let database = try NailDatabase(directory: state.url)
        try database.save(job)
        if damaged { try await database.queue.write { try $0.execute(sql: "UPDATE job SET body = 'rusak'") } }
        job.savedAt += seconds
        if let title { job.job.title = title }
        try writeJSON(job, path(job), in: state)
        let json = try Data(contentsOf: state.url.appendingPathComponent(path(job)))
        try writeJSON("cadangan sebelumnya", "cadangan-json/\(path(job))", in: state)
        let earlier = try Data(contentsOf: state.url.appendingPathComponent("cadangan-json/\(path(job))"))
        let file = state.url.appendingPathComponent("nail.sqlite"), before = try Data(contentsOf: file)

        #expect(try database.importLegacy(from: state.url) == .init(jobs: 0, unreadable: 0, newer: newer))
        #expect(try Data(contentsOf: file) == before)
        #expect(!exists(path(job), in: state))
        #expect(try Data(contentsOf: state.url.appendingPathComponent("cadangan-json/\(path(job))")) == earlier)
        #expect(try Data(contentsOf: state.url.appendingPathComponent("cadangan-json/\(path(job).dropLast(5)) 2.json")) == json)
        #expect(try database.importLegacy(from: state.url) == nil)
    }

    /// File yang lebih baru bisa sudah pindah saat file lain gagal, jadi jumlahnya ikut di error.
    @MainActor @Test func failedMoveStillCountsNewerJobs() async throws {
        let state = try TempFolder(), project = try TempFolder()
        var job = await sampleRunner(folder: project.url).saved
        let database = try NailDatabase(directory: state.url)
        try database.save(job)
        job.savedAt += 60
        job.job.title = "Judul lama"
        try writeJSON(job, path(job), in: state)
        try Data().write(to: state.url.appendingPathComponent("cadangan-json"))
        let error = #expect(throws: NailDatabase.BackupError.self) { try database.importLegacy(from: state.url) }
        #expect(error?.result == .init(jobs: 0, unreadable: 0, newer: 1))
        #expect(exists(path(job), in: state))
    }

    @Test func nothingToImport() throws {
        let state = try TempFolder()
        let database = try NailDatabase(directory: state.url)
        #expect(try database.importLegacy(from: state.url) == nil)
        #expect(!exists("cadangan-json", in: state))
    }
}
