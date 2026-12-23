import Testing
@testable import NailCore

func st(_ id: String, _ kind: StageKind) -> Stage {
    Stage(id: id, name: id, kind: kind, agent: .claude, model: nil, skill: "x", inputs: [],
          needsApproval: false, canRunCommands: false, isOptional: false)
}

func flow(_ stages: [Stage]) -> Workflow { Workflow(id: "w", name: "w", purpose: "", stages: stages) }

@Test func builtInsAreValidAndOrdered() {
    #expect(Workflow.builtIns.allSatisfy { $0.validate().isEmpty })
    let names = Dictionary(uniqueKeysWithValues: Workflow.builtIns.map { ($0.id, $0.stages.map(\.name)) })
    #expect(names["fitur-baru"] == ["Brainstorm", "Grill me", "Spec", "Desain UI", "Ticket", "Develop", "Test", "Review", "Coba", "Catat"])
    #expect(names["perbaiki-bug"] == ["Cari penyebab", "Develop", "Test", "Review", "Coba", "Catat"])
    #expect(names["perubahan-kecil"] == ["Develop", "Test", "Review"])
    #expect(names["matangkan-ide"] == ["Brainstorm", "Grill me", "Spec"])
}

@Test func stageFlagsMatchSpec() {
    let s = Dictionary(uniqueKeysWithValues: Workflow.builtIns[0].stages.map { ($0.name, $0) })
    #expect(["Spec", "Desain UI", "Ticket", "Catat"].allSatisfy { s[$0]!.needsApproval })
    #expect(s["Desain UI"]!.isOptional && s["Catat"]!.isOptional)
    #expect(s["Test"]!.canRunCommands && !s["Review"]!.canRunCommands)
    #expect(Workflow.builtIns[1].stages[0].canRunCommands)
}

@Test(arguments: [
    ([], WorkflowIssue.empty),
    ([st("a", .work), st("a", .check)], .duplicateStageID("a")),
    ([st("a", .work), st("b", .conversation)], .conversationAfterWork("b")),
    ([st("a", .work), st("b", .document)], .documentBetweenWorkAndTryOut("b")),
    ([st("a", .ticketSplit), st("b", .ticketSplit), st("c", .work)], .multipleTicketSplits),
    ([st("a", .ticketSplit), st("b", .document), st("c", .work)], .ticketSplitNotBeforeWork),
    ([st("a", .ticketSplit)], .ticketSplitNotBeforeWork),
    ([st("a", .check), st("b", .work)], .checkWithoutWork("a")),
    ([st("a", .work), st("b", .tryOut), st("c", .tryOut)], .multipleTryOuts),
    ([st("a", .document), st("b", .tryOut)], .tryOutWithoutWork),
    ([st("a", .work), st("b", .tryOut), st("c", .check)], .tryOutBeforeTickets),
] as [([Stage], WorkflowIssue)])
func rejectsInvalidOrder(stages: [Stage], issue: WorkflowIssue) {
    #expect(flow(stages).validate().contains(issue))
}

@Test func skillRequiredExceptTryOut() {
    var a = st("a", .work); a.skill = " "
    var b = st("b", .tryOut); b.skill = ""
    #expect(flow([a, b]).validate() == [.missingSkill("a")])
}

@Test func documentsAreAllowedAfterTryOut() {
    #expect(flow([st("a", .work), st("b", .tryOut), st("c", .document)]).validate().isEmpty)
}
