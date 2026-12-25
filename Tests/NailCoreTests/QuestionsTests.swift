import Testing
@testable import NailCore

@Test func questionsFromTheAgentAreCleaned() {
    let cleaned = AgentQuestion.cleaned([
        AgentQuestion("  Siapa pemakainya? ", options: [" Saya ", "", "Saya", "Kasir", "Pembeli", "Admin", "Tamu"]),
        AgentQuestion("   ", options: ["A", "B"]),
        AgentQuestion("Dua", options: []), AgentQuestion("Tiga", options: []), AgentQuestion("Empat", options: []),
    ])
    #expect(cleaned.map(\.text) == ["Siapa pemakainya?", "Dua", "Tiga"])
    #expect(cleaned[0].options == ["Saya", "Kasir", "Pembeli", "Admin"])
}

@Test func replyKeepsQuestionsNextToTheirAnswers() {
    let questions = [AgentQuestion("Siapa?", options: ["Saya", "Kasir"]), AgentQuestion("Dari mana?", options: []),
                     AgentQuestion("Kapan?", options: [])]
    #expect(questionReply(questions, answers: [2: .own(" Besok "), 0: .option("Saya"), 1: .own("  ")])
            == "Siapa?\nSaya\n\nKapan?\nBesok")
    #expect(questionReply(questions, answers: [1: .own(" \n")]) == nil)
    #expect(questionReply(questions, answers: [:]) == nil)
}

@MainActor @Test func acceptedMessageClosesTheQuestions() async {
    let adapter = FakeAdapter { request in
        [.init(delay: .milliseconds(60), event: .finished(.conversation(
            reply: "Baik.", draft: "# Draf",
            questions: request.message == nil ? [AgentQuestion("Siapa?", options: ["Saya", "Kasir"])] : [])))]
    }
    let job = Job(project: "nail", title: "Uji", request: "Uji", workflow: Workflow.builtIns[0])
    let runner = JobRunner(job: job, adapters: [.claude: adapter], slots: AgentSlots(), operations: FakeOperations())
    runner.send(.start)
    await runner.waitUntilIdle()
    #expect(runner.questions["brainstorm"]?.count == 1)
    #expect(!runner.say("  ", stageID: "brainstorm"))
    #expect(runner.questions["brainstorm"]?.count == 1)
    #expect(runner.say("Saya", stageID: "brainstorm"))
    #expect(runner.questions["brainstorm"] == nil)
    await runner.waitUntilIdle()
    #expect(runner.questions["brainstorm"] == nil)
}

@MainActor @Test func demoAsksWithChoices() async {
    let job = Job(project: "nail", title: "Uji", request: "Uji", workflow: Workflow.builtIns[0])
    let runner = JobRunner(job: job, adapters: DemoData.adapters(speed: 0), slots: AgentSlots(), operations: FakeOperations())
    runner.send(.start)
    await runner.waitUntilIdle()
    #expect(runner.questions["brainstorm"]?.count == 3)
    runner.acceptConversation(stageID: "brainstorm")
    await runner.waitUntilIdle()
    #expect(runner.questions["grill"]?.count == 1)
    #expect(DemoData.runners(speed: 0)[1].questions["grill"]?.count == 1)
}
