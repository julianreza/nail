import Testing
@testable import NailCore

private func ticket(_ id: String, _ dependsOn: [String] = []) -> Ticket { Ticket(id: id, title: id, dependsOn: dependsOn) }

@Test func waitingTicketsSitUnderWhatTheyWaitFor() {
    let map = ticketMap([ticket("T01"), ticket("T02"), ticket("T03"), ticket("T04", ["T02"]), ticket("T05", ["T04", "T01"])], columns: 3)
    #expect(map.map(\.rows) == [[[0, 1, 2]], [[nil, 3, nil]], [[nil, 4, nil]]])
    #expect(map.allSatisfy { !$0.isStuck })
}

@Test func mapWrapsAndSurvivesBrokenPlans() {
    #expect(ticketMap([ticket("a"), ticket("b"), ticket("c")], columns: 2).map(\.rows) == [[[0, 1], [2, nil]]])
    // Dua ticket menunggu yang sama: yang kedua mengisi kolom kosong.
    #expect(ticketMap([ticket("a"), ticket("b", ["a"]), ticket("c", ["a"])], columns: 2).map(\.rows) == [[[0, nil]], [[1, 2]]])
    let loop = ticketMap([ticket("a"), ticket("b", ["c"]), ticket("c", ["b"])], columns: 3)
    #expect(loop.map(\.isStuck) == [false, true])
    #expect(ticketMap([ticket("a", ["tidak-ada"]), ticket("a")], columns: 3).map(\.rows) == [[[0, 1, nil]]])
    #expect(ticketMap([], columns: 3).isEmpty)
}

@Test func specPointsAreReadWithTheirNames() {
    let titles = specPointTitles(in: ["spec": "## Poin\nS1 Login\n- S2: Bayar dengan QRIS\n**S3** Laporan\nSelesai", "a": "S1 Lain"])
    #expect(titles == ["S1": "Login", "S2": "Bayar dengan QRIS", "S3": "Laporan"])
}

@MainActor @Test func ticketCommentsReviseThePlan() async throws {
    let runner = DemoData.runners(speed: 0)[4]
    runner.send(.approved(stageID: "desain-ui"))
    await runner.waitUntilIdle()
    #expect(runner.job.stageStatus["ticket"] == .waitingOwner)
    let pay = try #require(runner.job.tickets.first { $0.id == "T02" })
    #expect(!runner.comment(onTicket: pay, text: "  "))
    #expect(!runner.comment(onTicket: ticket("T99"), text: "x"))
    #expect(runner.comment(onTicket: pay, text: "Struk dicetak"))
    #expect(runner.unsentComments(stageID: "ticket") == 1)
    runner.requestRevision(stageID: "ticket")
    #expect(runner.job.stageStatus["ticket"] == .running)
    #expect(!runner.comment(onTicket: pay, text: "x"))
    await runner.waitUntilIdle()
    #expect(runner.job.stageStatus["ticket"] == .waitingOwner)
    #expect(runner.job.tickets.first { $0.id == "T02" }?.doneWhen.last == "Struk dicetak")
    #expect(runner.ticketComments.map(\.resolved) == [true])
    #expect(runner.unsentComments(stageID: "ticket") == 0)
}

@MainActor @Test func failedPlanRevisionKeepsPlanAndComments() async {
    let source = DemoData.runners(speed: 0)[4]
    source.send(.approved(stageID: "desain-ui"))
    await source.waitUntilIdle()
    let runner = JobRunner(job: source.job, adapters: [.claude: FakeAdapter { _ in [.init(event: .failed(.quotaExceeded))] }],
                           slots: AgentSlots(), operations: FakeOperations())
    runner.comment(onTicket: source.job.tickets[0], text: "Pecah dua")
    runner.requestRevision(stageID: "ticket")
    await runner.waitUntilIdle()
    #expect(runner.job.stageStatus["ticket"] == .waitingQuota)
    #expect(runner.job.tickets == source.job.tickets)
    #expect(runner.unsentComments(stageID: "ticket") == 1)
}
