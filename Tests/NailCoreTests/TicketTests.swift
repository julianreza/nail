import Testing
@testable import NailCore

@Test func completePlanHasNoIssues() {
    let plan = [Ticket(id: "T01", title: "Login", covers: ["S1"]),
                Ticket(id: "T02", title: "Bayar", covers: ["S2"], dependsOn: ["T01"])]
    #expect(checkTicketPlan(plan, specPoints: ["S1", "S2"]).isEmpty)
}

@Test func uncoveredPointWarnsButDoesNotBlock() {
    let i = checkTicketPlan([Ticket(id: "T01", title: "Login", covers: ["S1"])], specPoints: ["S1", "S2"])
    #expect(i == [.uncovered("S2")] && !i[0].blocksApproval)
}

@Test func circularPlansBlock() {
    let cyc = checkTicketPlan([Ticket(id: "T01", title: "a", dependsOn: ["T02"]),
                               Ticket(id: "T02", title: "b", dependsOn: ["T01"]),
                               Ticket(id: "T03", title: "c", dependsOn: ["T02"])], specPoints: [])
    #expect(cyc == [.cycle(["T01", "T02"])] && cyc[0].blocksApproval)
    #expect(checkTicketPlan([Ticket(id: "T01", title: "a", dependsOn: ["T01"])], specPoints: []) == [.cycle(["T01"])])
}

@Test func otherBrokenPlansBlock() {
    let unknown = checkTicketPlan([Ticket(id: "T01", title: "a", dependsOn: ["T09"])], specPoints: [])
    #expect(unknown == [.unknownDependency(ticket: "T01", dependency: "T09")] && unknown[0].blocksApproval)
    let double = checkTicketPlan([Ticket(id: "T01", title: "a"), Ticket(id: "T01", title: "b")], specPoints: [])
    #expect(double == [.duplicateID("T01")] && double[0].blocksApproval)
    #expect(checkTicketPlan([], specPoints: ["S1"]) == [.empty])
}
