import Testing
@testable import NailCore

@Test func specIsReadIntoGoalPointsAndLimits() throws {
    let spec = try #require(SpecDocument("""
    # Spec

    ## Tujuan
    Kasir menerima QRIS.

    ## Poin
    Semua poin wajib.
    S1 Login
    - Akun benar masuk
    S2: Bayar
    Selesai kalau:
    - [ ] Nominal sama
      - S1 sudah selesai
    Catatan bayar.

    ## Tidak termasuk
    - S9 Kartu kredit

    ## Risiko
    Jaringan putus.
    """))
    #expect(spec.goal == "Kasir menerima QRIS.")
    #expect(spec.points == [SpecPoint(id: "S1", title: "Login", doneWhen: ["Akun benar masuk"]),
                            SpecPoint(id: "S2", title: "Bayar", doneWhen: ["Nominal sama", "S1 sudah selesai"], note: "Catatan bayar.")])
    #expect(spec.excluded == "- S9 Kartu kredit")
    #expect(spec.others == [.init(title: "Poin", text: "Semua poin wajib."), .init(title: "Risiko", text: "Jaringan putus.")])
}

@Test func pointsMayBeHeadingsOrBold() throws {
    let spec = try #require(SpecDocument("## Poin\n### S1 — Login\n#### Selesai kalau\n- a\n#### Data\nx\n### **S2 Bayar**\n## Lain\ny"))
    #expect(spec.points == [SpecPoint(id: "S1", title: "Login", doneWhen: ["a"], note: "Data\nx"), SpecPoint(id: "S2", title: "Bayar")])
    #expect(spec.others == [.init(title: "Lain", text: "y")])
}

@Test func documentsWithoutClearPointsStayDocuments() {
    #expect(SpecDocument("# Catatan\n- Uang disimpan sebagai rupiah.") == nil)
    #expect(SpecDocument("S1 Login\nS1 Bayar") == nil)
    #expect(SpecDocument("") == nil)
}

@MainActor private func specRunner(_ adapter: FakeAdapter? = nil) async -> JobRunner {
    let source = DemoData.runners(speed: 0)[1]
    source.acceptConversation(stageID: "grill")
    await source.waitUntilIdle()
    guard let adapter else { return source }
    return JobRunner(job: source.job, adapters: [.claude: adapter], slots: AgentSlots(), operations: FakeOperations())
}

@MainActor @Test func pointCommentsReviseTheSpec() async throws {
    let runner = await specRunner()
    #expect(runner.job.stageStatus["spec"] == .waitingOwner)
    #expect(!runner.comment(onSection: "S2 Bayar dengan QRIS", text: " \n", stageID: "spec"))
    #expect(!runner.comment(onSection: "", text: "x", stageID: "grill"))
    #expect(runner.comment(onSection: "S2 Bayar dengan QRIS", text: "Struk dicetak", stageID: "spec"))
    #expect(runner.comment(onSection: "", text: "Tambah diskon", stageID: "spec"))
    #expect(runner.unsentComments(stageID: "spec") == 2)
    runner.requestRevision(stageID: "spec")
    #expect(runner.job.stageStatus["spec"] == .running)
    await runner.waitUntilIdle()
    let spec = try #require(SpecDocument(runner.job.documents["spec"] ?? ""))
    #expect(spec.points[1].doneWhen.last == "Struk dicetak")
    #expect(spec.others.last == .init(title: "Catatan", text: "- Tambah diskon"))
    #expect(runner.job.stageStatus["spec"] == .waitingOwner)
    #expect(runner.unsentComments(stageID: "spec") == 0)
}

@MainActor @Test func failedSpecRevisionKeepsDocumentAndComments() async {
    let runner = await specRunner(FakeAdapter { request in
        #expect(request.message?.contains("S1 Login") == true)
        return [.init(event: .failed(.quotaExceeded))]
    })
    let before = runner.job.documents["spec"]
    runner.comment(onSection: "S1 Login", text: "Pakai PIN", stageID: "spec")
    runner.requestRevision(stageID: "spec")
    await runner.waitUntilIdle()
    #expect(runner.job.stageStatus["spec"] == .waitingQuota)
    #expect(runner.job.documents["spec"] == before)
    #expect(runner.unsentComments(stageID: "spec") == 1)
}
