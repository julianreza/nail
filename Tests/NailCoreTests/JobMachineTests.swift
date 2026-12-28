import Foundation
import Testing
@testable import NailCore

// MARK: - Helper

private func job(_ id: String) -> Job {
    Job(project: "nail", title: "Pembayaran QRIS",
        request: "Tambahkan pembayaran QRIS", workflow: Workflow.builtIns.first { $0.id == id }!)
}

private func small() -> Job {
    var j = job("perubahan-kecil")
    _ = j.apply(.start)
    return j
}

private func withSpecWaiting() -> Job {
    var j = job("fitur-baru")
    _ = j.apply(.start)
    _ = j.apply(.conversationAccepted(stageID: "brainstorm", draft: "# Ide"))
    _ = j.apply(.conversationAccepted(stageID: "grill", draft: "# Grill"))
    _ = j.apply(.documentReady(stageID: "spec", text: "# Spec"))
    return j
}

private func atTicketStage() -> Job {
    var j = withSpecWaiting()
    _ = j.apply(.approved(stageID: "spec"))
    _ = j.apply(.skipped(stageID: "desain-ui"))
    return j
}

private func withTickets(_ plan: [Ticket]) -> (Job, [JobEffect]) {
    var j = atTicketStage()
    _ = j.apply(.ticketsProposed(plan, specPoints: []))
    let effects = j.apply(.approved(stageID: "ticket"))
    return (j, effects)
}

private func passChecks(_ id: String, _ j: inout Job) {
    _ = j.apply(.ticketStarted(ticketID: id, stageID: "develop"))
    _ = j.apply(.workFinished(ticketID: id, stageID: "develop"))
    _ = j.apply(.ticketStarted(ticketID: id, stageID: "test"))
    _ = j.apply(.checkFinished(ticketID: id, stageID: "test", passed: true, findings: []))
    _ = j.apply(.ticketStarted(ticketID: id, stageID: "review"))
    _ = j.apply(.checkFinished(ticketID: id, stageID: "review", passed: true, findings: []))
}

@discardableResult
private func pass(_ id: String, _ j: inout Job) -> [JobEffect] {
    passChecks(id, &j)
    return j.apply(.ticketMerged(ticketID: id))
}

// MARK: - Tes

@Test func walksFrontStages() {
    var j = job("fitur-baru")
    #expect(j.apply(.start) == [.runStage(stageID: "brainstorm")])
    #expect(j.stageStatus["brainstorm"] == .waitingOwner)
    #expect(j.apply(.conversationAccepted(stageID: "brainstorm", draft: "# Ide")) == [.runStage(stageID: "grill")])
    #expect(j.apply(.conversationAccepted(stageID: "grill", draft: "# Grill")) == [.runStage(stageID: "spec")])
    #expect(j.apply(.documentReady(stageID: "spec", text: "# Spec")).isEmpty && j.stageStatus["spec"] == .waitingOwner)
    #expect(j.apply(.approved(stageID: "spec")) == [.runStage(stageID: "desain-ui")])
    #expect(j.apply(.skipped(stageID: "desain-ui")) == [.runStage(stageID: "ticket")])
}

@Test func duplicateApprovalIsIgnored() {
    var j = withSpecWaiting()
    _ = j.apply(.approved(stageID: "spec"))
    #expect(j.apply(.approved(stageID: "spec")).isEmpty)
}

@Test func brokenTicketPlanCannotBeApproved() {
    var j = atTicketStage()
    _ = j.apply(.ticketsProposed([Ticket(id: "T01", title: "a", dependsOn: ["T09"])], specPoints: []))
    #expect(j.apply(.approved(stageID: "ticket")).isEmpty && j.stageStatus["ticket"] == .waitingOwner)
}

@Test func onlyReadyTicketsStart() {
    var (j, fx) = withTickets([
        Ticket(id: "T01", title: "a"), Ticket(id: "T02", title: "b"),
        Ticket(id: "T03", title: "c", dependsOn: ["T01"]),
    ])
    #expect(fx == [.runTicketStage(ticketID: "T01", stageID: "develop"),
                   .runTicketStage(ticketID: "T02", stageID: "develop")])
    #expect(pass("T01", &j) == [.runTicketStage(ticketID: "T03", stageID: "develop")])
}

@Test func failedCheckReturnsToWorkThenAsksOwner() {
    var j = small()
    for attempt in 1...3 {
        _ = j.apply(.ticketStarted(ticketID: "T01", stageID: "develop"))
        _ = j.apply(.workFinished(ticketID: "T01", stageID: "develop"))
        _ = j.apply(.ticketStarted(ticketID: "T01", stageID: "test"))
        let fx = j.apply(.checkFinished(ticketID: "T01", stageID: "test", passed: false, findings: ["Tombol mati"]))
        #expect(fx == (attempt < 3 ? [.runTicketStage(ticketID: "T01", stageID: "develop")] : []))
        #expect(j.tickets[0].findings == ["Tombol mati"])
    }
    #expect(j.tickets[0].status == .needsOwner(.tooManyAttempts))
}

@Test func conflictIsRetriedOnce() {
    var j = small()
    passChecks("T01", &j)
    #expect(j.apply(.ticketConflicted(ticketID: "T01")) == [.runTicketStage(ticketID: "T01", stageID: "develop", mode: .resume)])
    passChecks("T01", &j)
    #expect(j.apply(.ticketConflicted(ticketID: "T01")).isEmpty && j.tickets[0].status == .needsOwner(.mergeConflict))
}

@Test func quotaWaitsAndRestartsSameStage() {
    var j = small()
    _ = j.apply(.ticketStarted(ticketID: "T01", stageID: "develop"))
    #expect(j.apply(.ticketFailed(ticketID: "T01", .quotaExceeded)).isEmpty)
    #expect(j.tickets[0].status == .waitingQuota(stageID: "develop"))
    #expect(j.apply(.ticketRetried(ticketID: "T01")) == [.runTicketStage(ticketID: "T01", stageID: "develop", mode: .restart)])
}

@Test func cancellingADependencyAsksOwner() {
    var (j, _) = withTickets([Ticket(id: "T01", title: "a"),
                              Ticket(id: "T02", title: "b", dependsOn: ["T01"])])
    _ = j.apply(.ticketCancelled(ticketID: "T01"))
    #expect(j.tickets[1].status == .needsOwner(.dependencyCancelled("T01")))
    #expect(j.apply(.workFinished(ticketID: "T01", stageID: "develop")).isEmpty)
    #expect(j.apply(.ticketRetried(ticketID: "T02")) == [.runTicketStage(ticketID: "T02", stageID: "develop", mode: .restart)])
}

@Test func tryOutFeedbackLoopsThenMerges() {
    var (j, _) = withTickets([Ticket(id: "T01", title: "a")])
    #expect(pass("T01", &j) == [.runCombinedTests])
    _ = j.apply(.combinedTestsFinished(.init(passed: true, summary: "12 tes lulus")))
    #expect(j.stageStatus["coba"] == .waitingOwner)
    #expect(j.apply(.tryOutFeedback("Tombol terlalu kecil")) == [.runTicketStage(ticketID: "T02", stageID: "develop")])
    #expect(pass("T02", &j) == [.runCombinedTests])
    _ = j.apply(.combinedTestsFinished(.init(passed: true, summary: "12 tes lulus")))
    #expect(j.apply(.approved(stageID: "coba")) == [.runStage(stageID: "catat")])
    #expect(j.apply(.skipped(stageID: "catat")).isEmpty && j.phase == .readyToMerge)
    #expect(j.apply(.mergeConfirmed) == [.mergeToMain] && j.phase == .merging)
    #expect(j.apply(.mergeFinished).isEmpty && j.phase == .merged)
}

@Test func failedStageWaitsForRerun() {
    var j = withSpecWaiting()
    _ = j.apply(.stageFailed(stageID: "spec", .quotaExceeded))
    #expect(j.stageStatus["spec"] == .waitingQuota)
    #expect(j.apply(.stageRerun(stageID: "spec")) == [.runStage(stageID: "spec")])
    #expect(j.stageStatus["spec"] == .running)
}

@Test func ideaWorkflowCompletesWithoutMerge() {
    var j = job("matangkan-ide")
    _ = j.apply(.start)
    _ = j.apply(.conversationAccepted(stageID: "brainstorm", draft: "# Ide"))
    _ = j.apply(.conversationAccepted(stageID: "grill", draft: "# Grill"))
    _ = j.apply(.documentReady(stageID: "spec", text: "# Spec"))
    #expect(j.apply(.approved(stageID: "spec")).isEmpty && j.phase == .completed)
}

@Test func editingADocumentFlagsLaterStages() {
    var j = withSpecWaiting()
    _ = j.apply(.approved(stageID: "spec"))
    _ = j.apply(.documentEdited(stageID: "brainstorm", text: "# Ide baru"))
    #expect(j.stageStatus["grill"] == .needsReview && j.stageStatus["spec"] == .needsReview)
    #expect(j.apply(.reviewConfirmed(stageID: "grill")).isEmpty && j.stageStatus["grill"] == .done)
}

@Test func smallWorkflowIsReadyWithoutTryOut() {
    var j = small()
    #expect(pass("T01", &j) == [.runCombinedTests])
    _ = j.apply(.combinedTestsFinished(.init(passed: false, summary: "2 tes gagal")))
    #expect(j.phase == .readyToMerge && j.combinedTests?.passed == false)
}

@Test func editWorkflowKeepsStartedStages() throws {
    var j = job("fitur-baru")
    _ = j.apply(.start)
    var d = WorkflowDraft(j.workflow)
    d.insert(kind: .document, name: "Riset", skill: "riset", at: 2)
    try j.editWorkflow(d.workflow)
    #expect(j.workflow.stages[2].name == "Riset")
    d.remove("brainstorm")
    #expect(throws: WorkflowEditError.changesStartedStage("brainstorm")) { try j.editWorkflow(d.workflow) }
}

// MARK: - Perbaikan mesin

/// Ticket yang sudah siap digabung tidak boleh dijadwalkan ulang ke tahap Kerja
/// hanya karena ticket lain selesai digabung.
@Test func mergingOneTicketLeavesTheOtherWaiting() {
    var (j, _) = withTickets([Ticket(id: "T01", title: "a"), Ticket(id: "T02", title: "b")])
    passChecks("T01", &j)
    passChecks("T02", &j)
    #expect(j.tickets[1].currentStageID == nil && j.tickets[1].status == .queued)
    #expect(j.apply(.ticketMerged(ticketID: "T01")).isEmpty)
    #expect(j.tickets[1].status == .queued && j.tickets[1].currentStageID == nil)
}

/// Coba yang dilewati saat ticket masih berjalan hanya ditandai lewat;
/// Catat baru dimulai setelah tes gabungan selesai.
@Test func skippedTryOutStartsNotesAfterCombinedTests() {
    var (j, _) = withTickets([Ticket(id: "T01", title: "a")])
    #expect(j.tickets[0].status == .queued)
    #expect(j.apply(.skipped(stageID: "coba")).isEmpty)
    #expect(j.stageStatus["coba"] == .skipped)
    #expect(j.stageStatus["catat"] == nil)
    #expect(pass("T01", &j) == [.runCombinedTests])
    #expect(j.stageStatus["catat"] == nil)
    #expect(j.apply(.combinedTestsFinished(.init(passed: true, summary: "12 tes lulus")))
            == [.runStage(stageID: "catat")])
    #expect(j.stageStatus["catat"] == .running)
}

/// Ulangi hanya berlaku untuk ticket yang butuh pemilik atau menunggu kuota.
@Test func retryIsIgnoredWhileTicketRuns() {
    var j = small()
    _ = j.apply(.ticketStarted(ticketID: "T01", stageID: "develop"))
    #expect(j.apply(.ticketRetried(ticketID: "T01")).isEmpty)
    #expect(j.tickets[0].status == .running(stageID: "develop"))
}

/// Ticket yang sudah melewati sebuah tahap tidak membuat tahap itu boleh dihapus.
@Test func removingAStageTicketsPassedIsRefused() throws {
    var j = small()
    _ = j.apply(.ticketStarted(ticketID: "T01", stageID: "develop"))
    _ = j.apply(.workFinished(ticketID: "T01", stageID: "develop"))
    _ = j.apply(.ticketStarted(ticketID: "T01", stageID: "test"))
    _ = j.apply(.checkFinished(ticketID: "T01", stageID: "test", passed: true, findings: []))
    _ = j.apply(.ticketStarted(ticketID: "T01", stageID: "review"))
    var d = WorkflowDraft(j.workflow)
    d.remove("test")
    #expect(throws: WorkflowEditError.changesStartedStage("test")) { try j.editWorkflow(d.workflow) }
}

// MARK: - Perbaikan mesin, putaran kedua

/// Coba yang dilewati setelah tes gabungan selesai langsung membuka Catat;
/// pekerjaan tidak boleh berhenti di situ.
@Test func skippingTryOutAfterCombinedTestsOpensNotes() {
    var (j, _) = withTickets([Ticket(id: "T01", title: "a")])
    #expect(pass("T01", &j) == [.runCombinedTests])
    _ = j.apply(.combinedTestsFinished(.init(passed: true, summary: "12 tes lulus")))
    #expect(j.stageStatus["coba"] == .waitingOwner)
    #expect(j.apply(.skipped(stageID: "coba")) == [.runStage(stageID: "catat")])
    #expect(j.stageStatus["coba"] == .skipped && j.stageStatus["catat"] == .running)
}

/// Pecah ticket yang ticketnya sudah dijadwalkan tidak boleh diulang;
/// daftar ticket yang sedang berjalan akan tertimpa.
@Test func rerunCannotOverwriteStartedTickets() {
    var (j, _) = withTickets([Ticket(id: "T01", title: "a")])
    #expect(j.stageStatus["ticket"] == .done)
    #expect(j.apply(.stageRerun(stageID: "ticket")).isEmpty)
    #expect(j.stageStatus["ticket"] == .done)
    #expect(j.tickets.map(\.id) == ["T01"])
    #expect(j.tickets[0].status == .queued && j.tickets[0].currentStageID == "develop")
}

// MARK: - Perbaikan mesin, putaran ketiga

/// Semua ticket yang dibatalkan tidak boleh membuat pekerjaan macet: ticket boleh
/// diulang, tetapi ticket yang dependensinya belum selesai harus menunggu.
@Test func retryingACancelledTicketWaitsForItsDependency() {
    var (j, _) = withTickets([Ticket(id: "T01", title: "a"),
                              Ticket(id: "T02", title: "b", dependsOn: ["T01"])])
    _ = j.apply(.ticketCancelled(ticketID: "T01"))
    _ = j.apply(.ticketCancelled(ticketID: "T02"))
    #expect(j.tickets.allSatisfy { $0.status == .cancelled })

    // T02 belum jalan sebelum T01 selesai lagi.
    #expect(j.apply(.ticketRetried(ticketID: "T02")).isEmpty)
    #expect(j.tickets[1].status == .queued)
    #expect(j.tickets[1].currentStageID == nil)

    #expect(j.apply(.ticketRetried(ticketID: "T01"))
            == [.runTicketStage(ticketID: "T01", stageID: "develop", mode: .restart)])
    #expect(pass("T01", &j) == [.runTicketStage(ticketID: "T02", stageID: "develop")])
}

/// Setelah tes gabungan berjalan, ticket yang dibatalkan tidak bisa diulang lagi.
@Test func retryOfCancelledTicketStopsAfterCombinedTests() {
    var (j, _) = withTickets([Ticket(id: "T01", title: "a"),
                              Ticket(id: "T02", title: "b")])
    _ = j.apply(.ticketCancelled(ticketID: "T02"))
    #expect(pass("T01", &j) == [.runCombinedTests])
    _ = j.apply(.combinedTestsFinished(.init(passed: true, summary: "12 tes lulus")))
    #expect(j.apply(.ticketRetried(ticketID: "T02")).isEmpty)
    #expect(j.tickets[1].status == .cancelled)
}

// MARK: - Project nyata

private func readyToMerge() -> Job {
    var j = small()
    pass("T01", &j)
    _ = j.apply(.combinedTestsFinished(.init(passed: true, summary: "")))
    return j
}

@Test func mergedOnlyAfterGitSaysSo() {
    var j = readyToMerge()
    #expect(j.apply(.mergeFinished).isEmpty && j.phase == .readyToMerge)
    #expect(j.apply(.mergeConfirmed) == [.mergeToMain] && j.phase == .merging)
    #expect(j.apply(.mergeConfirmed).isEmpty)
    #expect(j.apply(.mergeFinished).isEmpty && j.phase == .merged)
}

@Test func stoppedMergeCanBeTriedAgain() {
    var j = readyToMerge()
    _ = j.apply(.mergeConfirmed)
    #expect(j.apply(.mergeStopped("x")).isEmpty && j.phase == .readyToMerge && j.mergeProblem == "x")
    #expect(j.apply(.mergeConfirmed) == [.mergeToMain] && j.mergeProblem == nil)
}

@Test func conflictWithTargetBecomesATicket() {
    var j = readyToMerge()
    _ = j.apply(.gitPrepared(JobGit(target: "utama", base: "a", branch: "nail/x")))
    _ = j.apply(.mergeConfirmed)
    #expect(j.apply(.mergeConflicted) == [.runTicketStage(ticketID: "T02", stageID: "develop")])
    #expect(j.phase == .active && j.combinedTests == nil)
    #expect(j.tickets[1].title == "Selesaikan bentrok dengan utama" && j.tickets[1].resolvesTarget == true)
    #expect(pass("T02", &j) == [.runCombinedTests])
    _ = j.apply(.combinedTestsFinished(.init(passed: true, summary: "")))
    #expect(j.phase == .readyToMerge)
}

@Test func retryOfAPassedTicketOnlyMerges() {
    var j = small()
    passChecks("T01", &j)
    _ = j.apply(.ticketMergeFailed(ticketID: "T01", "Disk penuh."))
    #expect(j.tickets[0].status == .needsOwner(.mergeFailed("Disk penuh.")))
    #expect(j.apply(.ticketRetried(ticketID: "T01")) == [.mergeTicket(ticketID: "T01")])
    #expect(j.tickets[0].status == .queued)
}

@Test func quotaHoldsTheOtherTickets() {
    var (j, _) = withTickets(["T01", "T02", "T03", "T04"].map { Ticket(id: $0, title: $0, dependsOn: $0 == "T04" ? ["T03"] : []) })
    _ = j.apply(.ticketStarted(ticketID: "T01", stageID: "develop"))
    _ = j.apply(.ticketStarted(ticketID: "T03", stageID: "develop"))
    #expect(j.apply(.ticketFailed(ticketID: "T01", .quotaExceeded)).isEmpty)
    #expect(j.tickets.map(\.status) == [.waitingQuota(stageID: "develop"), .waitingQuota(stageID: "develop"),
                                        .running(stageID: "develop"), .queued])
    // Yang baru siap ikut menunggu.
    #expect(j.apply(.workFinished(ticketID: "T03", stageID: "develop")).isEmpty)
    #expect(j.tickets[2].status == .waitingQuota(stageID: "test"))
    #expect(j.apply(.quotaResumed) == [("T01", "develop"), ("T02", "develop"), ("T03", "test")].map {
        .runTicketStage(ticketID: $0.0, stageID: $0.1, mode: .resume)
    })
    #expect(j.apply(.quotaResumed).isEmpty)
}

/// Mengulang satu ticket berarti kuotanya sudah ada lagi.
@Test func retryingOneTicketReleasesTheOthers() {
    var (j, _) = withTickets([Ticket(id: "T01", title: "a"), Ticket(id: "T02", title: "b")])
    _ = j.apply(.ticketStarted(ticketID: "T01", stageID: "develop"))
    _ = j.apply(.ticketFailed(ticketID: "T01", .quotaExceeded))
    #expect(j.apply(.ticketRetried(ticketID: "T02")) == [
        .runTicketStage(ticketID: "T02", stageID: "develop", mode: .restart),
        .runTicketStage(ticketID: "T01", stageID: "develop", mode: .resume),
    ])
}

@Test func quotaOfOneAgentLeavesOthersAlone() {
    var (j, _) = withTickets([Ticket(id: "T01", title: "a"), Ticket(id: "T02", title: "b")])
    _ = j.apply(.agentChanged(stageID: "test", .codex))
    _ = j.apply(.ticketStarted(ticketID: "T01", stageID: "develop"))
    _ = j.apply(.workFinished(ticketID: "T01", stageID: "develop"))
    _ = j.apply(.ticketStarted(ticketID: "T02", stageID: "develop"))
    _ = j.apply(.ticketFailed(ticketID: "T02", .quotaExceeded))
    #expect(j.tickets.map(\.status) == [.queued, .waitingQuota(stageID: "develop")])
}

@Test func emptyWorkNeedsTheOwner() {
    var j = small()
    _ = j.apply(.ticketStarted(ticketID: "T01", stageID: "develop"))
    #expect(j.apply(.workFinished(ticketID: "T01", stageID: "develop", changed: false)).isEmpty)
    #expect(j.tickets[0].status == .needsOwner(.noChanges))
    _ = j.apply(.ticketContinued(ticketID: "T01"))
    _ = j.apply(.ticketStarted(ticketID: "T01", stageID: "develop"))
    _ = j.apply(.workFinished(ticketID: "T01", stageID: "develop"))
    _ = j.apply(.ticketStarted(ticketID: "T01", stageID: "test"))
    _ = j.apply(.checkFinished(ticketID: "T01", stageID: "test", passed: false, findings: ["Tombol mati"]))
    _ = j.apply(.ticketStarted(ticketID: "T01", stageID: "develop"))
    #expect(j.apply(.workFinished(ticketID: "T01", stageID: "develop", changed: false))
            == [.runTicketStage(ticketID: "T01", stageID: "test")])
}

@Test func continueAndRetryDiffer() {
    for (event, mode) in [(JobEvent.ticketContinued(ticketID: "T01"), TurnMode.resume), (.ticketRetried(ticketID: "T01"), .restart)] {
        var j = small()
        #expect(j.apply(event).isEmpty)
        _ = j.apply(.ticketStarted(ticketID: "T01", stageID: "develop"))
        _ = j.apply(.ticketFailed(ticketID: "T01", .interrupted))
        #expect(j.apply(event) == [.runTicketStage(ticketID: "T01", stageID: "develop", mode: mode)])
    }
}

/// Mengulang tahap Cek saja tidak ada gunanya kalau temuannya belum diperbaiki.
@Test func retryAfterThreeFailuresGoesBackToWork() {
    var j = small()
    for _ in 1...3 {
        _ = j.apply(.ticketStarted(ticketID: "T01", stageID: "develop"))
        _ = j.apply(.workFinished(ticketID: "T01", stageID: "develop"))
        _ = j.apply(.ticketStarted(ticketID: "T01", stageID: "test"))
        _ = j.apply(.checkFinished(ticketID: "T01", stageID: "test", passed: false, findings: ["Tombol mati"]))
    }
    #expect(j.apply(.ticketRetried(ticketID: "T01")) == [.runTicketStage(ticketID: "T01", stageID: "develop", mode: .restart)])
    #expect(j.tickets[0].findings == ["Tombol mati"])
}

@Test func recordsFromGitAreKept() {
    var j = small()
    let git = TicketGit(branch: "nail/x-T01", base: "a"), tests = TestRun(command: "npm test", passed: true, output: "ok")
    _ = j.apply(.ticketRecorded(ticketID: "T01", git: git, suggestions: ["Rapikan"]))
    _ = j.apply(.ticketRecorded(ticketID: "T01", changes: [], tests: tests))
    #expect(j.tickets[0].git == git && j.tickets[0].tests == tests && j.tickets[0].suggestions == ["Rapikan"] && j.tickets[0].changes == [])
}

@Test func jobsSavedBeforeDevelopStillOpen() throws {
    let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Fixtures/pekerjaan-sebelum-develop.json")
    var j = try JSONDecoder().decode(Job.self, from: Data(contentsOf: file))
    #expect(j.isPlanSaved && j.git == nil && j.tickets.count == 2 && j.tickets[0].changes == nil)
    #expect(j.apply(.approved(stageID: "ticket")) == [.runTicketStage(ticketID: "T01", stageID: "develop")])
}
