import Foundation
import Testing
@testable import NailCore

private func sortedJSON(_ value: some Encodable) throws -> Data {
    let encoder = JSONEncoder()
    encoder.outputFormatting = .sortedKeys
    return try encoder.encode(value)
}

@MainActor private func sampleSavedJob() throws -> SavedJob {
    var job = Job(project: "kasir", title: "Catat penjualan", request: "Catat penjualan toko",
                  workflow: Workflow.builtIns[0], folder: "/tmp/kasir")
    job.documents = ["brainstorm": "isi-dokumen-unik", "spec": "# Spec"]
    let created = Date(timeIntervalSinceReferenceDate: 700_000_000.123456)
    return SavedJob(
        job: job, createdAt: created, savedAt: created.addingTimeInterval(90.5),
        chats: ["brainstorm": [ChatMessage(fromOwner: true, text: "isi-pesan-unik"),
                               ChatMessage(fromOwner: false, text: "Baik")],
                "grill": [ChatMessage(fromOwner: false, text: "Siapa pemakainya?")],
                "spec": []],
        drafts: ["grill": "Draf"], questions: ["grill": [AgentQuestion("Siapa?", options: ["Saya"])]],
        designComments: ["desain-ui": [DesignComment(screenID: "layar", path: "button", label: "Tombol",
                                                     text: "isi-komentar-unik desain")]],
        ticketComments: [TicketComment(ticketID: "T01", title: "Data", text: "isi-komentar-unik ticket")],
        documentComments: ["spec": [DocComment(section: "Tujuan", text: "isi-komentar-unik dokumen")]],
        sessions: ["brainstorm": "s-1"],
        records: [RunRecord(jobID: job.id, stageID: "brainstorm", stageName: "Brainstorm", agent: .claude,
                            start: created)],
        files: DocumentFiles(), active: ["grill"])
}

@Suite struct JobPartsTests {
    @MainActor @Test func splitJobComesBackWhole() throws {
        let saved = try sampleSavedJob()
        let back = try SavedJob(try saved.parts())
        #expect(try sortedJSON(back) == sortedJSON(saved))
    }

    @MainActor @Test func bodyDoesNotRepeatTheParts() throws {
        let parts = try sampleSavedJob().parts()
        let body = String(decoding: parts.body, as: UTF8.self)
        #expect(!body.contains("isi-pesan-unik") && !body.contains("isi-dokumen-unik") && !body.contains("isi-komentar-unik"))
    }

    @MainActor @Test func messagesKeepTheirOrder() throws {
        let saved = try sampleSavedJob()
        let parts = try saved.parts()
        #expect(try SavedJob(parts).chats["brainstorm"]?.map(\.id) == saved.chats["brainstorm"]?.map(\.id))
        #expect(parts.messages.filter { $0.stageID == "brainstorm" }.map(\.position) == [0, 1])
    }

    /// Baris dari database bisa datang dalam urutan apa saja.
    @MainActor @Test func rowOrderDoesNotMatter() throws {
        let saved = try sampleSavedJob()
        let parts = try saved.parts()
        let shuffled = JobParts(id: parts.id, title: parts.title, folder: parts.folder, createdAt: parts.createdAt,
                                savedAt: parts.savedAt, body: parts.body, messages: parts.messages.reversed(),
                                documents: parts.documents, comments: parts.comments.reversed(),
                                runs: parts.runs.reversed())
        #expect(try sortedJSON(SavedJob(shuffled)) == sortedJSON(saved))
    }

    /// Catatan sinkron file ikut utuh, jadi perubahan di disk masih dikenali.
    @MainActor @Test func syncedFilesComeBackWithTheJob() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("nail-tes-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let spec = Stage(id: "spec", name: "Spec", kind: .document, skill: "spec")
        let split = Stage(id: "ticket", name: "Ticket", kind: .ticketSplit, skill: "ticket")
        var job = Job(project: "kasir", title: "Catat penjualan", request: "Catat penjualan toko",
                      workflow: Workflow(id: "w", name: "W", purpose: "", stages: [spec, split]), folder: root.path)
        _ = job.apply(.start)
        _ = job.apply(.documentReady(stageID: "spec", text: "# Spec"))
        _ = job.apply(.ticketsProposed([Ticket(id: "T01", title: "Data")], specPoints: []))

        var saved = try sampleSavedJob()
        var files = DocumentFiles()
        #expect(try files.sync(job, in: root).isEmpty)
        saved = SavedJob(job: job, createdAt: saved.createdAt, savedAt: saved.savedAt, chats: saved.chats,
                         drafts: saved.drafts, questions: saved.questions, designComments: saved.designComments,
                         ticketComments: saved.ticketComments, documentComments: saved.documentComments,
                         sessions: saved.sessions, records: saved.records, files: files, active: saved.active)

        let back = try SavedJob(try saved.parts())
        #expect(back.files == files)
        var restored = back.files
        #expect(try restored.sync(back.job, in: root).isEmpty)

        let path = try #require(files.folder) + "/01-spec.md"
        try Data("# Diubah di luar Nail\n".utf8).write(to: root.appendingPathComponent(path))
        restored = back.files
        #expect(try restored.sync(back.job, in: root).map(\.path) == [path])
    }

    /// Waktu simpan tidak membuat body ditulis ulang.
    @MainActor @Test func bodyIgnoresSaveTime() throws {
        let saved = try sampleSavedJob()
        let later = SavedJob(job: saved.job, createdAt: saved.createdAt, savedAt: saved.savedAt.addingTimeInterval(60),
                             chats: saved.chats, drafts: saved.drafts, questions: saved.questions,
                             designComments: saved.designComments, ticketComments: saved.ticketComments,
                             documentComments: saved.documentComments, sessions: saved.sessions,
                             records: saved.records, files: saved.files, active: saved.active)
        #expect(try later.parts().body == saved.parts().body)
        #expect(try later.parts().savedAt == later.savedAt)
    }
}
