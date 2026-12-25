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
