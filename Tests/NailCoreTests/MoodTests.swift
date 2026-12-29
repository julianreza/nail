import Testing
@testable import NailCore

private func working(_ tickets: [String] = ["T01", "T02"]) -> Job {
    var job = Job(project: "nail", title: "Pembayaran QRIS", request: "x", workflow: Workflow.builtIns[0])
    _ = job.apply(.start)
    _ = job.apply(.conversationAccepted(stageID: "brainstorm", draft: "# Ide"))
    _ = job.apply(.conversationAccepted(stageID: "grill", draft: "# Grill"))
    _ = job.apply(.documentReady(stageID: "spec", text: "# Spec"))
    _ = job.apply(.approved(stageID: "spec"))
    _ = job.apply(.skipped(stageID: "desain-ui"))
    _ = job.apply(.ticketsProposed(tickets.map { Ticket(id: $0, title: $0) }, specPoints: []))
    _ = job.apply(.approved(stageID: "ticket"))
    return job
}

private func bugReadyToMerge() -> Job {
    var job = Job(project: "nail", title: "Tombol login mati", request: "x", workflow: Workflow.builtIns[2])
    _ = job.apply(.start)
    for (stage, isCheck) in [("develop", false), ("test", true), ("review", true)] {
        _ = job.apply(.ticketStarted(ticketID: "T01", stageID: stage))
        _ = job.apply(isCheck ? .checkFinished(ticketID: "T01", stageID: stage, passed: true, findings: [])
                      : .workFinished(ticketID: "T01", stageID: stage))
    }
    _ = job.apply(.ticketMerged(ticketID: "T01"))
    _ = job.apply(.combinedTestsFinished(.init(passed: true, summary: "5 tes lulus")))
    return job
}

@MainActor
private func runner(_ job: Job) -> JobRunner {
    JobRunner(job: job, adapters: [:], slots: AgentSlots(), operations: FakeOperations())
}

@MainActor @Test func moodIsIdleBeforeAnythingRuns() {
    #expect(mood(of: runner(Job(project: "nail", title: "x", request: "x", workflow: Workflow.builtIns[0]))) == .idle)
    #expect(mood(of: runner(working())) == .idle)
}

@MainActor @Test func moodFollowsTicketsInOrderOfUrgency() {
    var job = working()
    _ = job.apply(.ticketStarted(ticketID: "T01", stageID: "develop"))
    #expect(mood(of: runner(job)) == .working)
    // Satu bekerja, satu butuh pemilik.
    _ = job.apply(.ticketStarted(ticketID: "T02", stageID: "develop"))
    _ = job.apply(.permissionNeeded(ticketID: "T02", .command("npm publish")))
    #expect(mood(of: runner(job)) == .waiting)
}

/// Kuota habis masuk daftar Butuh Anda, tetapi tidak ada yang bisa diputuskan pemilik.
@MainActor @Test func moodIsIdleWhileWaitingForQuota() {
    var job = working(["T01"])
    _ = job.apply(.ticketStarted(ticketID: "T01", stageID: "develop"))
    _ = job.apply(.ticketFailed(ticketID: "T01", .quotaExceeded))
    #expect(!attention(in: [runner(job)]).isEmpty)
    #expect(mood(of: runner(job)) == .idle)
}

@MainActor @Test func moodIsFailedWhenAStageFails() {
    var job = Job(project: "nail", title: "x", request: "x", workflow: Workflow.builtIns[0])
    _ = job.apply(.start)
    _ = job.apply(.conversationAccepted(stageID: "brainstorm", draft: "# Ide"))
    _ = job.apply(.conversationAccepted(stageID: "grill", draft: "# Grill"))
    #expect(mood(of: runner(job)) == .working)
    _ = job.apply(.stageFailed(stageID: "spec", .notInstalled))
    #expect(mood(of: runner(job)) == .failed)
}

/// Gagal menang atas ticket yang masih berjalan.
@Test func failureOutranksEverything() {
    #expect(Mood.mostUrgent([.working, .failed, .waiting]) == .failed)
    #expect(Mood.mostUrgent([.working, .waiting]) == .waiting)
    #expect(Mood.mostUrgent([]) == .idle)
}

@MainActor @Test func moodWaitsOnlyAfterTheAgentReplies() {
    var talk = Job(project: "nail", title: "x", request: "x", workflow: Workflow.builtIns[0])
    _ = talk.apply(.start)
    let quiet = runner(talk)
    #expect(mood(of: quiet) != .waiting)
    quiet.seedChats(["brainstorm": [ChatMessage(fromOwner: false, text: "Apa masalah utamanya?")]])
    #expect(mood(of: quiet) == .waiting)
}

@MainActor @Test func moodIsDoneAfterTheMergeIsConfirmed() {
    var job = bugReadyToMerge()
    #expect(mood(of: runner(job)) == .waiting)
    _ = job.apply(.mergeConfirmed)
    #expect(mood(of: runner(job)) != .done)
    _ = job.apply(.mergeFinished)
    #expect(mood(of: runner(job)) == .done)
}
