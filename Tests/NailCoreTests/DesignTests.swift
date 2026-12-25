import Testing
@testable import NailCore

@MainActor private func designRunner(speed: Double = 0) -> JobRunner {
    DemoData.runners(speed: speed)[4]
}

@MainActor @Test func commentsAreSentTogetherAndResolvedByTheNewDesign() async {
    let runner = designRunner()
    let before = runner.job.designs["desain-ui"]
    #expect(runner.comment(on: ("body > button", "Tombol: Cek"), screenID: "bayar", text: " Kontraskan ", stageID: "desain-ui"))
    #expect(!runner.comment(on: ("body", "Bagian"), screenID: "bayar", text: "  ", stageID: "desain-ui"))
    #expect(!runner.comment(on: ("body", "Bagian"), screenID: "tidak-ada", text: "x", stageID: "desain-ui"))
    runner.requestRevision(stageID: "desain-ui")
    #expect(runner.job.stageStatus["desain-ui"] == .running)
    #expect(runner.designComments["desain-ui"]?.first?.resolved == false)
    #expect(!runner.comment(on: ("body", "Bagian"), screenID: "bayar", text: "x", stageID: "desain-ui"))
    await runner.waitUntilIdle()
    #expect(runner.job.stageStatus["desain-ui"] == .waitingOwner)
    #expect(runner.designComments["desain-ui"]?.first?.resolved == true)
    #expect(runner.job.designs["desain-ui"] != before)
}

@MainActor @Test func revisionWithoutOpenCommentsDoesNothing() {
    let runner = designRunner()
    runner.requestRevision(stageID: "desain-ui")
    #expect(runner.job.stageStatus["desain-ui"] == .waitingOwner)
}

@MainActor @Test func failedRevisionKeepsCommentsAndDesign() async {
    let job = designRunner().job
    let runner = JobRunner(job: job, adapters: [.claude: FakeAdapter { _ in [.init(event: .failed(.quotaExceeded))] }],
                           slots: AgentSlots(), operations: FakeOperations())
    runner.comment(on: ("body", "Bagian"), screenID: "bayar", text: "Rapatkan", stageID: "desain-ui")
    runner.requestRevision(stageID: "desain-ui")
    await runner.waitUntilIdle()
    #expect(runner.job.stageStatus["desain-ui"] == .waitingQuota)
    #expect(runner.designComments["desain-ui"]?.first?.resolved == false)
    #expect(runner.job.designs["desain-ui"] == job.designs["desain-ui"])
}

@Test func revisionMessageNamesScreenAndElement() {
    let screens = [DesignScreen(id: "bayar", name: "Layar bayar", html: "")]
    let message = revisionMessage(for: [
        DesignComment(screenID: "bayar", path: "body > p", label: "Teks: Total", text: "Perbesar"),
        DesignComment(screenID: "bayar", path: "body > a", label: "Tautan", text: "Lama", resolved: true),
    ], screens: screens)
    #expect(message?.contains("Layar bayar, Teks: Total (body > p)") == true)
    #expect(message?.contains("Lama") == false)
}
