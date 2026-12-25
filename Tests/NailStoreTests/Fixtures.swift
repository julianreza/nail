import Foundation
import NailCore

final class TempFolder {
    let url: URL
    init() throws {
        url = FileManager.default.temporaryDirectory.appendingPathComponent("nail-tes-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }
    deinit { try? FileManager.default.removeItem(at: url) }
}

private func script(_ request: AgentRequest) -> [FakeStep] {
    switch request.stage.kind {
    case .conversation:
        [.init(event: .session("s-\(request.stage.id)")),
         .init(event: .finished(.conversation(reply: "Baik", draft: "Draf \(request.stage.id)",
                                              questions: [AgentQuestion("Siapa?", options: ["Saya"])])))]
    case .ticketSplit:
        [.init(event: .finished(.tickets([Ticket(id: "T01", title: "Layar bayar", covers: ["S1"], isScreen: true),
                                         Ticket(id: "T02", title: "Data", dependsOn: ["T01"])], specPoints: ["S1"])))]
    default:
        [.init(event: .finished(.document("# \(request.stage.name)")))]
    }
}

/// Pekerjaan nyata yang sudah sampai rencana ticket, menunggu pemilik.
@MainActor func sampleRunner(folder: URL) async -> JobRunner {
    let job = Job(project: "kasir", title: "Catat penjualan", request: "Catat penjualan toko",
                  workflow: Workflow.builtIns[0], folder: folder.path)
    let runner = JobRunner(job: job, adapters: [.claude: FakeAdapter(script: script)], slots: AgentSlots(),
                           operations: FakeOperations())
    runner.send(.start)
    await runner.waitUntilIdle()
    for id in ["brainstorm", "grill"] {
        runner.acceptConversation(stageID: id)
        await runner.waitUntilIdle()
    }
    for id in ["spec", "desain-ui"] {
        runner.send(.approved(stageID: id))
        await runner.waitUntilIdle()
    }
    return runner
}
