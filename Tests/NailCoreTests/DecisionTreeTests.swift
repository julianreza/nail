import Testing
@testable import NailCore

@Test func branchesEndWithTheOwnersWayOut() {
    let branches = AgentQuestion("Siapa?", options: ["Kasir", "Pembeli"], effects: ["Kasir": ["Layar cepat"]])
        .branches(marksSuggestion: true)
    #expect(branches.map(\.title) == ["Kasir", "Pembeli", "Terserah agent", "Tulis sendiri"])
    #expect(branches.map(\.number) == [1, 2, 3, 4])
    #expect(branches.map(\.isSuggested) == [true, false, false, false])
    #expect(branches[0].effects == ["Layar cepat"])
    #expect(branches[2].effects == ["Agent memilih dan mencatat alasannya"])
}

@Test func suggestionNeedsAnAlternativeAndABuiltInSkill() {
    #expect(!AgentQuestion("Siapa?", options: ["Kasir"]).branches(marksSuggestion: true)[0].isSuggested)
    #expect(!AgentQuestion("Siapa?", options: ["Kasir", "Pembeli"]).branches(marksSuggestion: false)[0].isSuggested)
}

@Test func agentsOwnNoPreferenceIsNotRepeated() {
    let branches = AgentQuestion("Siapa?", options: ["Kasir", "Terserah agent"]).branches(marksSuggestion: true)
    #expect(branches.map(\.kind) == [.option, .noPreference, .own])
}

@Test func questionWithoutChoices() {
    let question = AgentQuestion("Siapa?", options: [])
    #expect(question.branches(marksSuggestion: true).map(\.kind) == [.noPreference, .own])
    #expect(!question.hasEffects)
}
