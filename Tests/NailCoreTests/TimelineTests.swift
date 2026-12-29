import Foundation
import Testing
@testable import NailCore

private let job = UUID()
private func date(_ seconds: TimeInterval) -> Date { Date(timeIntervalSince1970: seconds) }
private func record(_ start: TimeInterval, _ end: TimeInterval?, ticket: String? = "T01", stage: String = "develop",
                    agent: AgentID = .claude, waits: [DateInterval] = []) -> RunRecord {
    RunRecord(jobID: job, ticketID: ticket, stageID: stage, stageName: stage, agent: agent,
              start: date(start), end: end.map(date), waits: waits)
}
private let range = DateInterval(start: date(0), end: date(1000))

@Test func consecutiveRunsOfOneTicketBecomeOneBlock() {
    let lanes = timelineLanes([record(0, 100), record(110, 200, stage: "test"), record(600, 700)],
                              in: range, now: date(1000), mergeGap: 60)
    #expect(lanes.count == 1)
    #expect(lanes[0].blocks.map(\.stageNames) == [["develop", "test"], ["develop"]])
    #expect(lanes[0].blocks[0].end == date(200))
    #expect(lanes[0].rows == 1)
}

@Test func overlappingBlocksUseSeparateRowsAndAgentsSeparateLanes() {
    let lanes = timelineLanes([record(0, 300), record(100, 200, ticket: "T02"),
                               record(400, 500, ticket: "T02", agent: .codex), record(310, 400, ticket: "T03")],
                              in: range, now: date(1000))
    #expect(lanes.map(\.agent) == [.claude, .codex])
    #expect(lanes[0].rows == 2)
    #expect(lanes[0].blocks.map(\.row) == [0, 1, 0])
}

@Test func openRunReachesNowAndKeepsItsWait() {
    let open = record(100, nil)
    let lanes = timelineLanes([open], openWaits: [open.id: date(400)], in: range, now: date(900))
    let block = lanes[0].blocks[0]
    #expect(block.isRunning && block.isWaiting)
    #expect(block.end == date(900))
    #expect(block.waits == [DateInterval(start: date(400), end: date(900))])
}

@Test func blocksAreClippedToTheRangeAndShortOnesStayVisible() {
    let lanes = timelineLanes([record(-500, -10, ticket: "T09"), record(-50, 50), record(995, 996, ticket: "T02")],
                              in: range, now: date(1000), minimumLength: 100)
    #expect(lanes[0].blocks.map(\.ticketID) == ["T01", "T02"])
    #expect(lanes[0].blocks[0].start == date(0))
    // Blok pendek di ujung kanan digeser supaya tetap di dalam rentang.
    #expect(lanes[0].blocks[1].drawn == DateInterval(start: date(900), end: date(1000)))
}

@Test func byJobJoinsTicketsAndStagesOfOneJob() {
    let lanes = timelineLanes([record(0, 100, ticket: nil, stage: "spec"), record(110, 200), record(120, 150, ticket: "T02"),
                               record(900, 950)], in: range, now: date(1000), byJob: true, mergeGap: 60)
    #expect(lanes[0].blocks.map(\.stageNames) == [["spec", "develop"], ["develop"]])
    #expect(lanes[0].blocks.allSatisfy { $0.ticketID == nil } && lanes[0].blocks[0].end == date(200))
}

@Test func shortBlocksDoNotReachPastNow() {
    let lanes = timelineLanes([record(495, nil)], in: range, now: date(500), minimumLength: 100)
    #expect(lanes[0].blocks[0].drawn == DateInterval(start: date(400), end: date(500)))
}

@MainActor
private func runner(_ steps: [FakeStep], clock: @escaping () -> Date = { Date() }) -> JobRunner {
    let adapter = FakeAdapter { _ in steps }
    return JobRunner(job: Job(project: "p", title: "t", request: "r", workflow: Workflow.builtIns[2]),
                     adapters: [.claude: adapter], slots: AgentSlots(), operations: FakeOperations(), clock: clock)
}

@Test @MainActor func runnerRecordsEachRunWithItsLog() async {
    let adapter = FakeAdapter { request in
        request.stage.kind == .work
            ? [.init(event: .activity("Membaca file")), .init(event: .finished(.work(changedFiles: ["a"])))]
            : [.init(event: .finished(.verdict(passed: true, report: "Lulus", findings: [])))]
    }
    let runner = JobRunner(job: Job(project: "p", title: "t", request: "r", workflow: Workflow.builtIns[2]),
                           adapters: [.claude: adapter], slots: AgentSlots(), operations: FakeOperations())
    runner.send(.start)
    await runner.waitUntilIdle()
    #expect(runner.records.map(\.stageID) == ["develop", "test", "review"])
    #expect(runner.records.allSatisfy { $0.outcome == .succeeded && $0.end != nil && $0.ticketID == "T01" })
    let lines = runner.log["T01", default: []]
    #expect(lines.map(\.text) == ["Membaca file", "Mengubah 1 file", "Lulus", "Lulus"])
    #expect(lines[0].runID == runner.records[0].id)
    #expect(runner.activity["T01"] == lines.map(\.text))
}

@Test @MainActor func waitingForPermissionIsRecorded() async throws {
    var now = date(0)
    let runner = runner([.init(event: .permission(id: UUID(), .command("npm i"))),
                         .init(event: .failed(.other("rusak")))], clock: { now })
    runner.send(.start)
    while runner.permissions.isEmpty { try await Task.sleep(for: .milliseconds(1)) }
    #expect(runner.openWaits.count == 1)
    #expect(runner.log["T01"]?.last?.isQuestion == true)
    #expect(runner.activity["T01"] == nil)
    now = date(60)
    runner.answer(try #require(runner.permissions.first), .once)
    await runner.waitUntilIdle()
    #expect(runner.openWaits.isEmpty)
    #expect(runner.records[0].waits == [DateInterval(start: date(0), end: date(60))])
    #expect(runner.records[0].outcome == .failed)
}

@Test @MainActor func cancelledRunIsClosed() async throws {
    let runner = runner([.init(event: .permission(id: UUID(), .command("npm i")))])
    runner.send(.start)
    while runner.permissions.isEmpty { try await Task.sleep(for: .milliseconds(1)) }
    runner.send(.ticketCancelled(ticketID: "T01"))
    await runner.waitUntilIdle()
    #expect(runner.records[0].outcome == .cancelled)
    #expect(runner.records[0].end != nil && runner.openWaits.isEmpty)
    #expect(runner.records[0].waits.count == 1)
}

@Test func jobKnowsWhetherItStarted() {
    var job = Job(project: "p", title: "t", request: "r", workflow: Workflow.builtIns[2])
    #expect(!job.hasStarted)
    _ = job.apply(.start)
    #expect(job.hasStarted)
}
