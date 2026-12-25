import Testing
@testable import NailCore

private func ticket(_ id: String, _ dependsOn: [String] = [], _ status: TicketStatus = .queued) -> Ticket {
    var ticket = Ticket(id: id, title: id, dependsOn: dependsOn)
    ticket.status = status
    return ticket
}

/// "T01(T02 T03)" untuk T01 dengan dua anak.
private func text(_ nodes: [CrewNode]) -> String {
    nodes.map { $0.children.isEmpty ? $0.id : "\($0.id)(\(text($0.children)))" }.joined(separator: " ")
}

private func shape(_ tickets: [Ticket]) -> String { text(crew(of: tickets).chains) }

@Test func independentTicketsStandSideBySide() {
    #expect(shape([ticket("T01"), ticket("T02"), ticket("T03")]) == "T01 T02 T03")
}

@Test func dependentsHangUnderWhatTheyWaitFor() {
    #expect(shape([ticket("T01"), ticket("T02", ["T01"]), ticket("T03", ["T02"]), ticket("T04")]) == "T01(T02(T03)) T04")
    #expect(shape([ticket("T01"), ticket("T02", ["T01"]), ticket("T03", ["T01"])]) == "T01(T02 T03)")
}

@Test func severalDependenciesHangUnderTheLastOne() {
    #expect(shape([ticket("T01"), ticket("T02"), ticket("T03", ["T02", "T01"])]) == "T01 T02(T03)")
}

@Test func brokenDependenciesStillShowEveryTicketOnce() {
    #expect(shape([ticket("T01", ["T09"]), ticket("T02", ["T02"])]) == "T01 T02")
    let loop = [ticket("T01", ["T03"]), ticket("T02", ["T01"]), ticket("T03", ["T02"]), ticket("T04", ["T03"])]
    func ids(_ nodes: [CrewNode]) -> [String] { nodes.flatMap { [$0.id] + ids($0.children) } }
    #expect(ids(crew(of: loop).chains).sorted() == ["T01", "T02", "T03", "T04"])
}

@Test func onlyWholeChainsAreFolded() {
    let found = crew(of: [ticket("T01", [], .merged), ticket("T02", ["T01"], .running(stageID: "test")),
                          ticket("T03", [], .merged), ticket("T04", ["T03"], .cancelled), ticket("T05")])
    #expect(text(found.chains) == "T01(T02) T05")
    #expect(found.finished.map(\.id) == ["T03", "T04"])
}

@Test func finishedTicketsKeepTheirOrder() {
    let found = crew(of: [ticket("T01", [], .merged), ticket("T02", [], .merged), ticket("T03", ["T01"], .merged)])
    #expect(found.finished.map(\.id) == ["T01", "T02", "T03"])
}

@Test func columnsFollowTheWidth() {
    #expect([0, 259, 543, 544, 827, 828, 3000].map { crewColumns(width: $0) } == [1, 1, 1, 2, 2, 3, 3])
    // SwiftUI mengukur juga dengan lebar tak hingga.
    #expect(crewColumns(width: .infinity) == 3)
    #expect(crewColumns(width: .nan) == 1)
}

@Test func summaryLeavesOutZeroes() {
    #expect(crewSummary([ticket("T01", [], .running(stageID: "test")), ticket("T02", [], .needsOwner(.interrupted)), ticket("T03")])
            == "1 bekerja, 1 butuh Anda, 1 antre")
    #expect(crewSummary([ticket("T01", [], .merged), ticket("T02", [], .cancelled), ticket("T03", [], .waitingQuota(stageID: "test"))])
            == "1 menunggu kuota, 1 digabung, 1 dibatalkan")
}

// MARK: - Lewat mesin pekerjaan

private func start(_ plan: [Ticket]) -> Job {
    var job = Job(project: "nail", title: "Bayar", request: "Bayar", workflow: Workflow.builtIns[0])
    _ = job.apply(.start)
    _ = job.apply(.conversationAccepted(stageID: "brainstorm", draft: "a"))
    _ = job.apply(.conversationAccepted(stageID: "grill", draft: "a"))
    _ = job.apply(.documentReady(stageID: "spec", text: "a"))
    _ = job.apply(.approved(stageID: "spec"))
    _ = job.apply(.skipped(stageID: "desain-ui"))
    _ = job.apply(.ticketsProposed(plan, specPoints: []))
    _ = job.apply(.approved(stageID: "ticket"))
    return job
}

private func work(_ job: inout Job, _ id: String) {
    _ = job.apply(.ticketStarted(ticketID: id, stageID: "develop"))
    _ = job.apply(.workFinished(ticketID: id, stageID: "develop"))
}

private func check(_ job: inout Job, _ id: String, _ stage: String, passed: Bool = true) {
    _ = job.apply(.ticketStarted(ticketID: id, stageID: stage))
    _ = job.apply(.checkFinished(ticketID: id, stageID: stage, passed: passed, findings: []))
}

@Test func aTicketBetweenStagesKeepsItsProgress() {
    var job = start([ticket("T01"), ticket("T02", ["T01"])])
    #expect(job.tickets.map(\.hasBegun) == [false, false])
    #expect(job.tickets.map { $0.queueNote(in: job.tickets) } == ["Menunggu giliran agent", "Menunggu T01 selesai"])
    work(&job, "T01")
    #expect(job.tickets[0].status == .queued)
    #expect(job.tickets[0].hasBegun)
    #expect(job.tickets[0].stagesPassed(in: job.workflow) == 1)
    check(&job, "T01", "test", passed: false)
    #expect(job.tickets[0].hasBegun)
    #expect(job.tickets[0].stagesPassed(in: job.workflow) == 0)
    work(&job, "T01")
    check(&job, "T01", "test")
    check(&job, "T01", "review")
    #expect(job.tickets[0].stagesPassed(in: job.workflow) == 3)
    #expect(job.tickets[0].queueNote(in: job.tickets) == "Menunggu digabung")
}

@Test func waitingNoteNamesOnlyUnfinishedTickets() {
    let all = [ticket("T01", [], .merged), ticket("T02"), ticket("T03"), ticket("T04"), ticket("T05", ["T01", "T02", "T03"]),
               ticket("T06", ["T02", "T03", "T04"]), ticket("T07", ["T09"])]
    #expect(all[4].queueNote(in: all) == "Menunggu T02 dan T03 selesai")
    #expect(all[5].queueNote(in: all) == "Menunggu T02, T03, dan T04 selesai")
    #expect(all[6].queueNote(in: all) == "Menunggu giliran agent")
}

@Test func mergingHandsOffOnlyToTicketsItReleases() {
    var job = start([ticket("T01"), ticket("T02", ["T01"]), ticket("T03", ["T01"]), ticket("T04", ["T01", "T05"]), ticket("T05")])
    work(&job, "T01")
    check(&job, "T01", "test")
    check(&job, "T01", "review")
    let before = job.tickets
    _ = job.apply(.ticketMerged(ticketID: "T01"))
    #expect(crewHandoffs(from: before, to: job.tickets) == ["T02", "T03"])
    #expect(crewHandoffs(from: job.tickets, to: job.tickets).isEmpty)
    #expect(crewHandoffs(from: [], to: job.tickets).isEmpty)
}

@Test func tryOutFixJoinsAsItsOwnChain() {
    var job = start([ticket("T01")])
    work(&job, "T01")
    check(&job, "T01", "test")
    check(&job, "T01", "review")
    _ = job.apply(.ticketMerged(ticketID: "T01"))
    _ = job.apply(.combinedTestsFinished(.init(passed: true, summary: "Lulus")))
    let before = job.tickets
    _ = job.apply(.tryOutFeedback("Tombolnya kecil"))
    let found = crew(of: job.tickets)
    #expect(text(found.chains) == "T02")
    #expect(found.finished.map(\.id) == ["T01"])
    #expect(crewHandoffs(from: before, to: job.tickets).isEmpty)
}
