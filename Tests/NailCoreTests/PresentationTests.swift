import Testing
@testable import NailCore

private func ticketsJob(_ plan: [Ticket]) -> Job {
    var job = Job(project: "nail", title: "Pembayaran QRIS",
                  request: "Tambahkan pembayaran QRIS", workflow: Workflow.builtIns[0])
    _ = job.apply(.start)
    _ = job.apply(.conversationAccepted(stageID: "brainstorm", draft: "# Ide"))
    _ = job.apply(.conversationAccepted(stageID: "grill", draft: "# Grill"))
    _ = job.apply(.documentReady(stageID: "spec", text: "# Spec"))
    _ = job.apply(.approved(stageID: "spec"))
    _ = job.apply(.skipped(stageID: "desain-ui"))
    _ = job.apply(.ticketsProposed(plan, specPoints: []))
    _ = job.apply(.approved(stageID: "ticket"))
    return job
}

private func passChecks(_ id: String, _ job: inout Job) {
    _ = job.apply(.ticketStarted(ticketID: id, stageID: "develop"))
    _ = job.apply(.workFinished(ticketID: id, stageID: "develop"))
    _ = job.apply(.ticketStarted(ticketID: id, stageID: "test"))
    _ = job.apply(.checkFinished(ticketID: id, stageID: "test", passed: true, findings: []))
    _ = job.apply(.ticketStarted(ticketID: id, stageID: "review"))
    _ = job.apply(.checkFinished(ticketID: id, stageID: "review", passed: true, findings: []))
}

@MainActor
private func runner(_ job: Job) -> JobRunner {
    JobRunner(job: job, adapters: [:], slots: AgentSlots(), operations: FakeOperations())
}

@Test func dotsSitAtTheTicketStage() {
    var job = ticketsJob([Ticket(id: "T01", title: "Login"), Ticket(id: "T02", title: "Bayar"),
                          Ticket(id: "T03", title: "Laporan", dependsOn: ["T01"])])
    _ = job.apply(.ticketStarted(ticketID: "T02", stageID: "develop"))
    _ = job.apply(.ticketStarted(ticketID: "T01", stageID: "develop"))
    _ = job.apply(.workFinished(ticketID: "T01", stageID: "develop"))
    _ = job.apply(.ticketStarted(ticketID: "T01", stageID: "test"))
    _ = job.apply(.checkFinished(ticketID: "T01", stageID: "test", passed: true, findings: []))
    _ = job.apply(.ticketStarted(ticketID: "T01", stageID: "review"))
    let items = pipeline(for: job)
    #expect(items.first { $0.id == "review" }?.dots.map(\.id) == ["T01"])
    #expect(items.first { $0.id == "develop" }?.dots.map(\.id) == ["T02"])
    #expect(items.first { $0.id == "develop" }?.dots.contains { $0.id == "T03" } == false)
}

@Test func crowdedStageOverflows() {
    let plan = (1...20).map { Ticket(id: String(format: "T%02d", $0), title: "Tiket \($0)") }
    var job = ticketsJob(plan)
    for ticket in plan { _ = job.apply(.ticketStarted(ticketID: ticket.id, stageID: "develop")) }
    _ = job.apply(.permissionNeeded(ticketID: "T17", .command("npm publish")))
    let develop = pipeline(for: job).first { $0.id == "develop" }!
    #expect(develop.dots.count == 6)
    #expect(develop.overflow == 14)
    #expect(develop.dots[0].id == "T17")
    #expect(develop.dots[0].needsOwner)
}

@Test func perTicketStatusIsDerived() {
    let untouched = ticketsJob([])
    #expect(pipeline(for: untouched).first { $0.id == "develop" }?.status == .notStarted)

    var partial = ticketsJob([Ticket(id: "T01", title: "a"), Ticket(id: "T02", title: "b")])
    _ = partial.apply(.ticketStarted(ticketID: "T01", stageID: "develop"))
    #expect(pipeline(for: partial).first { $0.id == "develop" }?.status == .running)

    var waiting = partial
    _ = waiting.apply(.permissionNeeded(ticketID: "T01", .command("npm publish")))
    #expect(pipeline(for: waiting).first { $0.id == "develop" }?.status == .waitingOwner)

    var done = partial
    for id in ["T01", "T02"] {
        passChecks(id, &done)
        _ = done.apply(.ticketMerged(ticketID: id))
    }
    let items = pipeline(for: done)
    #expect(items.first { $0.id == "develop" }?.status == .done)
    #expect(items.first { $0.id == "test" }?.status == .done)
}

@MainActor @Test func attentionListsWhatWaits() {
    var spec = Job(project: "nail", title: "Pembayaran QRIS", request: "x", workflow: Workflow.builtIns[0])
    _ = spec.apply(.start)
    _ = spec.apply(.conversationAccepted(stageID: "brainstorm", draft: "# Ide"))
    _ = spec.apply(.conversationAccepted(stageID: "grill", draft: "# Grill"))
    _ = spec.apply(.documentReady(stageID: "spec", text: "# Spec"))

    var permission = ticketsJob([Ticket(id: "T01", title: "Login")])
    _ = permission.apply(.ticketStarted(ticketID: "T01", stageID: "develop"))
    _ = permission.apply(.permissionNeeded(ticketID: "T01", .command("npm publish")))

    var quota = ticketsJob([Ticket(id: "T01", title: "Login")])
    _ = quota.apply(.ticketStarted(ticketID: "T01", stageID: "develop"))
    _ = quota.apply(.ticketFailed(ticketID: "T01", .quotaExceeded))

    var tryOut = ticketsJob([Ticket(id: "T01", title: "Login")])
    passChecks("T01", &tryOut)
    _ = tryOut.apply(.ticketMerged(ticketID: "T01"))
    _ = tryOut.apply(.combinedTestsFinished(.init(passed: true, summary: "12 tes lulus")))

    var ready = Job(project: "nail", title: "Tombol login mati", request: "x", workflow: Workflow.builtIns[2])
    _ = ready.apply(.start)
    passChecks("T01", &ready)
    _ = ready.apply(.ticketMerged(ticketID: "T01"))
    _ = ready.apply(.combinedTestsFinished(.init(passed: true, summary: "5 tes lulus")))

    let items = attention(in: [runner(spec), runner(permission), runner(quota), runner(tryOut), runner(ready)])
    #expect(items.count == 5)
    #expect(items.first { $0.stageID == "spec" }?.detail == "Menunggu persetujuan Anda.")
    #expect(items.contains { $0.ticketID == "T01" && $0.detail == "Agent minta izin menjalankan npm publish." })
    #expect(items.contains { $0.ticketID == "T01" && $0.detail == "Menunggu kuota" })
    #expect(items.contains { $0.stageID == "coba" })
    #expect(items.contains { $0.stageID == nil && $0.title == "Siap digabung" })

    // Percakapan baru muncul setelah agent menjawab.
    var talk = Job(project: "nail", title: "Pembayaran QRIS", request: "x", workflow: Workflow.builtIns[0])
    _ = talk.apply(.start)
    let quiet = runner(talk)
    #expect(attention(in: [quiet]).isEmpty)
    quiet.seedChats(["brainstorm": [ChatMessage(fromOwner: false, text: "Apa masalah utamanya?")]])
    #expect(attention(in: [quiet]).count == 1)
}

@Test func labelsAreIndonesian() {
    var job = ticketsJob([Ticket(id: "T01", title: "Login")])
    var ticket = job.tickets[0]
    let workflow = job.workflow

    #expect(ticket.statusLabel(in: workflow) == "Antre")
    ticket.status = .running(stageID: "develop")
    #expect(ticket.statusLabel(in: workflow) == "Develop")
    ticket.status = .waitingQuota(stageID: "develop")
    #expect(ticket.statusLabel(in: workflow) == "Menunggu kuota")
    ticket.status = .needsOwner(.permission("npm publish"))
    #expect(ticket.statusLabel(in: workflow) == "Butuh Anda")
    ticket.status = .merged
    #expect(ticket.statusLabel(in: workflow) == "Digabung")
    ticket.status = .cancelled
    #expect(ticket.statusLabel(in: workflow) == "Dibatalkan")

    _ = job.apply(.skipped(stageID: "ticket"))
    #expect(StageKind.ticketSplit.label == "Pecah ticket")
    #expect(StageKind.conversation.label == "Percakapan")
    #expect(AgentID.claude.displayName == "Claude")
}

// MARK: - Perbaikan tampilan

/// Ticket yang dibatalkan tidak menahan tahapnya tetap "berjalan".
@Test func cancelledTicketsDoNotHoldAStageOpen() {
    var job = ticketsJob([Ticket(id: "T01", title: "a"), Ticket(id: "T02", title: "b")])
    passChecks("T01", &job)
    _ = job.apply(.ticketMerged(ticketID: "T01"))
    _ = job.apply(.ticketCancelled(ticketID: "T02"))
    let items = pipeline(for: job)
    #expect(items.first { $0.id == "develop" }?.status == .done)
    #expect(items.first { $0.id == "test" }?.status == .done)
    #expect(items.first { $0.id == "review" }?.status == .done)
}

/// Tahap yang menunggu kuota muncul di daftar perhatian.
@MainActor @Test func waitingStageAppearsInAttention() {
    var spec = Job(project: "nail", title: "Pembayaran QRIS", request: "x", workflow: Workflow.builtIns[0])
    _ = spec.apply(.start)
    _ = spec.apply(.conversationAccepted(stageID: "brainstorm", draft: "# Ide"))
    _ = spec.apply(.conversationAccepted(stageID: "grill", draft: "# Grill"))
    _ = spec.apply(.stageFailed(stageID: "spec", .quotaExceeded))
    let items = attention(in: [runner(spec)])
    #expect(items.count == 1)
    #expect(items.first?.stageID == "spec")
    #expect(items.first?.detail == "Menunggu kuota")
}

/// Ticket yang sudah lulus dan menunggu digabung berarti tahap per ticket-nya selesai.
@Test func ticketsWaitingToMergeShowTheirStagesDone() {
    var job = ticketsJob([Ticket(id: "T01", title: "a"), Ticket(id: "T02", title: "b")])
    passChecks("T01", &job)
    passChecks("T02", &job)
    #expect(job.tickets.allSatisfy { $0.status == .queued && $0.currentStageID == nil })
    let items = pipeline(for: job)
    #expect(items.first { $0.id == "develop" }?.status == .done)
    #expect(items.first { $0.id == "test" }?.status == .done)
    #expect(items.first { $0.id == "review" }?.status == .done)
}

@Test func onlyStagesWithResultsCanBeReopened() {
    func canReopen(_ status: StageStatus) -> Bool {
        PipelineItem(id: "spec", name: "Spec", agent: .claude, status: status).canReopen
    }
    #expect(canReopen(.done))
    #expect(canReopen(.needsReview))
    for status in [StageStatus.notStarted, .running, .waitingOwner, .skipped, .waitingQuota, .failed("x")] {
        #expect(!canReopen(status))
    }
}
