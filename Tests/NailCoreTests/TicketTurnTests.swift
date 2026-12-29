import Foundation
import Testing
@testable import NailCore

/// Giliran ticket di JobRunner: jatah, izin, tes dari Nail, dan pemulihan. Git-nya dites di ProjectOperationsTests.
@MainActor @Suite struct TicketTurnTests {
    private final class Recorder: JobOperations, @unchecked Sendable {
        private let lock = NSLock()
        private var stored: [String] = []
        private var active = 0
        private(set) var peak = 0
        var tests: @Sendable (Ticket) -> TestRun? = { _ in nil }
        var openFails = false
        var recovery: [Recovery] = []
        var final = FinalMerge.merged

        var calls: [String] { lock.withLock { stored } }
        private func note(_ text: String) { lock.withLock { stored.append(text) } }

        func prepare(_ job: Job) async -> Result<JobGit?, AgentFailure> {
            note("prepare")
            try? await Task.sleep(for: .milliseconds(20))
            return .success(JobGit(target: "main", base: "a", branch: "nail/x"))
        }
        func openTurn(_ ticket: Ticket, stage: Stage, job: Job, mode: TurnMode) async -> Result<(TicketGit, Workplace)?, AgentFailure> {
            note("open \(ticket.id) \(stage.id) \(mode) \(job.git?.branch ?? "tanpa git")")
            return openFails ? .failure(.other("Git gagal.")) : .success(nil)
        }
        func runTests(_ ticket: Ticket, job: Job) async -> TestRun? { tests(ticket) }
        func mergeTicket(_ ticketID: String, job: Job) async -> TicketMerge {
            lock.withLock { active += 1; peak = max(peak, active) }
            try? await Task.sleep(for: .milliseconds(20))
            lock.withLock { active -= 1 }
            note("merge \(ticketID)")
            return .merged
        }
        func runCombinedTests(job: Job) async -> CombinedTests {
            note("combined")
            return CombinedTests(passed: true, summary: "")
        }
        func mergeToMain(job: Job) async -> FinalMerge { final }
        func recover(_ job: Job) async -> [Recovery] { recovery }
        var app: (@Sendable () -> LaunchedApp)?
        func launch(_ job: Job) async -> Result<LaunchedApp, AgentFailure> {
            try? await Task.sleep(for: .milliseconds(20))
            return app.map { .success($0()) } ?? .failure(.interrupted)
        }
        func allow(site: String) async { note("allow \(site)") }
        func remember(_ mark: ProcessMark, isRunning: Bool) async { note("proses \(isRunning)") }
    }

    private static let folder = "/tidak/ada/uji"

    private func plan(_ tickets: [Ticket]) -> Job {
        var job = Job(project: "uji", title: "Uji", request: "x", workflow: Workflow.builtIns[0])
        _ = job.apply(.start)
        for id in ["brainstorm", "grill"] { _ = job.apply(.conversationAccepted(stageID: id, draft: "x")) }
        _ = job.apply(.documentReady(stageID: "spec", text: "x"))
        _ = job.apply(.approved(stageID: "spec"))
        _ = job.apply(.skipped(stageID: "desain-ui"))
        _ = job.apply(.ticketsProposed(tickets, specPoints: []))
        return job
    }

    private static let two = [Ticket(id: "T01", title: "a"), Ticket(id: "T02", title: "b")]

    @Sendable private nonisolated static func script(_ request: AgentRequest) -> [FakeStep] {
        request.stage.kind == .work ? [.init(event: .finished(.work(changedFiles: [])))]
            : [.init(event: .finished(.verdict(passed: true, report: "", findings: [])))]
    }

    private func runner(_ job: Job, _ operations: Recorder = Recorder(), slots: AgentSlots = AgentSlots(),
                        script: @escaping @Sendable (AgentRequest) -> [FakeStep] = TicketTurnTests.script) -> JobRunner {
        JobRunner(job: job, adapters: [.claude: FakeAdapter(script: script)], slots: slots, operations: operations)
    }

    private func waitFor(_ condition: () -> Bool) async {
        for _ in 0..<10_000 where !condition() { try? await Task.sleep(for: .milliseconds(1)) }
    }

    /// Jatah yang bocor membuat `acquire` menunggu selamanya, jadi diperiksa dengan batas waktu.
    private func isFree(_ slots: AgentSlots) async -> Bool {
        let task = Task { try await slots.acquire() }
        let timer = Task { try await Task.sleep(for: .seconds(5)); task.cancel() }
        defer { timer.cancel() }
        guard (try? await task.value) != nil else { return false }
        await slots.release()
        return true
    }

    /// Ticket T01 meminta izin untuk situs yang disebut.
    @Sendable private nonisolated static func asking(_ request: AgentRequest) -> [FakeStep] {
        guard request.stage.kind == .work, request.ticket?.id == "T01" else { return script(request) }
        return [.init(event: .permission(id: UUID(), .site("pub.dev"))), .init(event: .finished(.work(changedFiles: [])))]
    }

    // MARK: Jatah dan izin

    @Test func waitingForPermissionFreesTheSlot() async {
        let slots = AgentSlots(limit: 1)
        let runner = runner(plan(Self.two), slots: slots, script: Self.asking)
        runner.send(.approved(stageID: "ticket"))
        await waitFor { runner.job.tickets[1].status == .merged }
        #expect(runner.job.tickets.map(\.status) == [.needsOwner(.site("pub.dev")), .merged])
        runner.answer(runner.permissions[0], .once)
        await runner.waitUntilIdle()
        #expect(runner.job.tickets[0].status == .merged)
        #expect(await isFree(slots))
    }

    /// Jawaban menunggu jatah kalau semuanya sedang dipakai.
    @Test func answerWaitsForASlot() async throws {
        let slots = AgentSlots(limit: 1)
        let runner = runner(plan([Self.two[0]]), slots: slots, script: Self.asking)
        runner.send(.approved(stageID: "ticket"))
        await waitFor { !runner.permissions.isEmpty }
        try await slots.acquire()
        runner.answer(runner.permissions[0], .once)
        try await Task.sleep(for: .milliseconds(100))
        #expect(runner.job.tickets[0].currentStageID == "develop")
        await slots.release()
        await runner.waitUntilIdle()
        #expect(runner.job.tickets[0].status == .merged)
    }

    @Test func lateAnswersDoNotLeakSlots() async throws {
        let slots = AgentSlots(limit: 1)
        let runner = runner(plan([Self.two[0]]), slots: slots, script: Self.asking)
        runner.send(.approved(stageID: "ticket"))
        await waitFor { !runner.permissions.isEmpty }
        let card = runner.permissions[0]
        // Dijawab saat jatahnya penuh, lalu dihentikan sebelum mendapat jatah.
        try await slots.acquire()
        runner.answer(card, .once)
        runner.send(.ticketCancelled(ticketID: "T01"))
        runner.answer(card, .deny)
        await slots.release()
        await runner.waitUntilIdle()
        #expect(runner.job.tickets[0].status == .cancelled && runner.permissions.isEmpty)
        #expect(await isFree(slots))
    }

    @Test func alwaysRemembersTheSite() async {
        for (decision, expected) in [(PermissionDecision.always, true), (.once, false), (.deny, false)] {
            let operations = Recorder()
            let runner = runner(plan([Self.two[0]]), operations, script: Self.asking)
            runner.send(.approved(stageID: "ticket"))
            await waitFor { !runner.permissions.isEmpty }
            runner.answer(runner.permissions[0], decision)
            await runner.waitUntilIdle()
            if expected { await waitFor { operations.calls.contains("allow pub.dev") } }
            #expect(operations.calls.contains("allow pub.dev") == expected)
        }
    }

    // MARK: Hasil

    @Test func ownTestsDecideTheResult() async {
        let operations = Recorder(), count = Counter()
        operations.tests = { _ in count.next() == 1 ? TestRun(command: "npm test", passed: false, output: "baris akhir") : TestRun(command: "npm test", passed: true, output: "") }
        let runner = runner(plan([Self.two[0]]), operations) { request in
            if request.stage.id == "develop" { count.findings(request.ticket?.findings ?? []) }
            return TicketTurnTests.script(request)
        }
        runner.send(.approved(stageID: "ticket"))
        await runner.waitUntilIdle()
        #expect(count.seen == [[], ["Perintah tes gagal.\nbaris akhir"]])
        #expect(runner.job.tickets[0].status == .merged && runner.job.tickets[0].tests?.passed == true)
    }

    @Test func threeFailuresAskTheOwner() async {
        let operations = Recorder()
        operations.tests = { _ in TestRun(command: "npm test", passed: false, output: "") }
        let runner = runner(plan([Self.two[0]]), operations)
        runner.send(.approved(stageID: "ticket"))
        await runner.waitUntilIdle()
        #expect(runner.job.tickets[0].status == .needsOwner(.tooManyAttempts))
        #expect(operations.calls.filter { $0.hasPrefix("open T01 develop") }.count == 3)
    }

    @Test func mergesRunOneAtATime() async {
        let operations = Recorder(), tickets = (1...4).map { Ticket(id: "T0\($0)", title: "a") }
        let runner = runner(plan(tickets), operations, slots: AgentSlots(limit: 4))
        runner.send(.approved(stageID: "ticket"))
        await runner.waitUntilIdle()
        #expect(operations.peak == 1 && operations.calls.filter { $0.hasPrefix("merge") }.count == 4)
        // Branch pekerjaan disiapkan sekali, sebelum giliran pertama.
        #expect(operations.calls.filter { $0 == "prepare" }.count == 1)
        #expect(!operations.calls.contains { $0.hasSuffix("tanpa git") })
    }

    @Test func failureOutsideTheAgentIsShown() async {
        let operations = Recorder(), slots = AgentSlots(limit: 1)
        operations.openFails = true
        let runner = runner(plan([Self.two[0]]), operations, slots: slots)
        runner.send(.approved(stageID: "ticket"))
        await runner.waitUntilIdle()
        #expect(runner.job.tickets[0].status == .needsOwner(.agentError("Git gagal.")))
        #expect(await isFree(slots))
        operations.openFails = false
        runner.send(.ticketContinued(ticketID: "T01"))
        await runner.waitUntilIdle()
        #expect(operations.calls.contains("open T01 develop resume nail/x"))
        #expect(runner.job.tickets[0].status == .merged)
    }

    @Test func stoppedMergeShowsItsReason() async {
        let operations = Recorder()
        operations.final = .stopped("Ada perubahan.")
        let runner = runner(plan([Self.two[0]]), operations)
        runner.send(.approved(stageID: "ticket"))
        await runner.waitUntilIdle()
        runner.send(.approved(stageID: "coba"))
        await runner.waitUntilIdle()
        runner.send(.skipped(stageID: "catat"))
        runner.send(.mergeConfirmed)
        #expect(runner.job.phase == .merging)
        await runner.waitUntilIdle()
        #expect(runner.job.phase == .readyToMerge && runner.job.mergeProblem == "Ada perubahan.")
    }

    // MARK: Dibuka lagi

    private func saved(_ job: Job) -> SavedJob {
        JobRunner(job: job, adapters: [:], slots: AgentSlots(), operations: FakeOperations()).saved
    }

    private func reopen(_ job: Job, _ operations: Recorder = Recorder()) -> JobRunner {
        JobRunner(saved: saved(job), adapters: [.claude: FakeAdapter(script: Self.script)], slots: AgentSlots(), operations: operations)
    }

    @Test func reopeningMarksRunningTicketsInterrupted() {
        var job = plan([Ticket(id: "T01", title: "a"), Ticket(id: "T02", title: "b"), Ticket(id: "T03", title: "c"),
                        Ticket(id: "T04", title: "d", dependsOn: ["T01"])])
        _ = job.apply(.approved(stageID: "ticket"))
        _ = job.apply(.ticketStarted(ticketID: "T01", stageID: "develop"))
        _ = job.apply(.ticketStarted(ticketID: "T03", stageID: "develop"))
        _ = job.apply(.permissionNeeded(ticketID: "T03", .site("pub.dev")))
        #expect(saved(job).wasRunning)
        let again = reopen(job)
        #expect(again.job.tickets.map(\.status) == [.needsOwner(.interrupted), .needsOwner(.interrupted), .needsOwner(.interrupted), .queued])
        #expect(!again.saved.wasRunning)
    }

    private func passed(_ tickets: [Ticket]) -> Job {
        var job = plan(tickets)
        job = Job(copying: job, folder: Self.folder)
        _ = job.apply(.approved(stageID: "ticket"))
        for ticket in tickets {
            _ = job.apply(.ticketStarted(ticketID: ticket.id, stageID: "develop"))
            _ = job.apply(.workFinished(ticketID: ticket.id, stageID: "develop"))
            for stage in ["test", "review"] {
                _ = job.apply(.ticketStarted(ticketID: ticket.id, stageID: stage))
                _ = job.apply(.checkFinished(ticketID: ticket.id, stageID: stage, passed: true, findings: []))
            }
        }
        return job
    }

    @Test func recoveryFinishesInterruptedMerges() async {
        let operations = Recorder()
        operations.recovery = [.ticketMerged("T01")]
        let runner = reopen(passed(Self.two), operations)
        await runner.recover()
        await runner.waitUntilIdle()
        // T01 sudah digabung git; hanya T02 yang diulang, dan tes gabungannya sekali.
        #expect(operations.calls.filter { !$0.hasPrefix("prepare") } == ["merge T02", "combined"])
        #expect(runner.job.tickets.allSatisfy { $0.status == .merged })

        var job = passed([Self.two[0]])
        _ = job.apply(.ticketMerged(ticketID: "T01"))
        _ = job.apply(.combinedTestsFinished(CombinedTests(passed: true, summary: "")))
        _ = job.apply(.approved(stageID: "coba"))
        _ = job.apply(.skipped(stageID: "catat"))
        _ = job.apply(.mergeConfirmed)
        let merged = Recorder()
        merged.recovery = [.mergedToMain]
        let done = reopen(job, merged)
        await done.recover()
        #expect(done.job.phase == .merged)
        let stopped = reopen(job)
        await stopped.recover()
        #expect(stopped.job.phase == .readyToMerge && stopped.job.mergeProblem != nil)
    }

    @Test func interruptedCombinedTestsRunAgain() async {
        var job = passed([Self.two[0]])
        _ = job.apply(.ticketMerged(ticketID: "T01"))
        for recovery in [[], [Recovery.ticketMerged("T01")]] {
            let operations = Recorder()
            operations.recovery = recovery
            let runner = reopen(job, operations)
            await runner.recover()
            await runner.waitUntilIdle()
            #expect(operations.calls == ["combined"] && runner.job.stageStatus["coba"] == .waitingOwner)
        }
    }

    // MARK: Temuan pemeriksaan akhir

    /// Ticket yang dilanjutkan selama tes gabungan berjalan membuat hasil tesnya tidak berlaku.
    @Test func staleCombinedTestsAreIgnored() {
        var job = passed(Self.two)
        _ = job.apply(.ticketMerged(ticketID: "T01"))
        #expect(job.apply(.ticketCancelled(ticketID: "T02")) == [.runCombinedTests])
        _ = job.apply(.ticketContinued(ticketID: "T02"))
        _ = job.apply(.combinedTestsFinished(CombinedTests(passed: true, summary: "")))
        #expect(job.phase == .active && job.combinedTests == nil)
        #expect(job.apply(.ticketMerged(ticketID: "T02")) == [.runCombinedTests])
    }

    @Test func feedbackTestsRunAgainAfterReopening() {
        var job = passed([Self.two[0]])
        _ = job.apply(.ticketMerged(ticketID: "T01"))
        _ = job.apply(.combinedTestsFinished(CombinedTests(passed: true, summary: "")))
        _ = job.apply(.tryOutFeedback("Lambat"))
        _ = job.apply(.ticketMerged(ticketID: "T02"))
        #expect(job.apply(.reopened) == [.runCombinedTests])
    }

    /// T02 dihentikan selagi menunggu giliran gabung; T01 sudah terlanjur digabung.
    @Test func stoppedTicketIsNotMerged() async {
        let operations = Recorder()
        let runner = reopen(passed(Self.two), operations)
        await runner.recover()
        await waitFor { runner.mergingTicket == "T01" }
        runner.send(.ticketCancelled(ticketID: "T01"))
        runner.send(.ticketCancelled(ticketID: "T02"))
        await runner.waitUntilIdle()
        #expect(operations.calls.filter { !$0.hasPrefix("prepare") } == ["merge T01", "combined"])
        #expect(runner.job.tickets.map(\.status) == [.merged, .cancelled])
    }

    /// Agent selesai walau izinnya tidak pernah dijawab.
    @Test func resultWithoutAnAnswerStillCounts() async {
        let runner = JobRunner(job: plan([Self.two[0]]), adapters: [.claude: Impatient()], slots: AgentSlots(), operations: Recorder())
        runner.send(.approved(stageID: "ticket"))
        await waitFor { runner.job.tickets[0].status == .merged }
        #expect(runner.job.tickets[0].status == .merged && runner.permissions.isEmpty && runner.openWaits.isEmpty)
    }

    private struct Impatient: AgentAdapter {
        let id = AgentID.claude
        func health() async -> AgentHealth { AgentHealth(installed: true, loggedIn: true) }
        func answer(permission id: UUID, _ decision: PermissionDecision) async {}
        func run(_ request: AgentRequest) -> AsyncStream<AgentEvent> {
            AsyncStream { continuation in
                if request.stage.kind == .work { continuation.yield(.permission(id: UUID(), .site("pub.dev"))) }
                continuation.yield(.finished(request.stage.kind == .work ? .work(changedFiles: []) : .verdict(passed: true, report: "", findings: [])))
                continuation.finish()
            }
        }
    }

    @Test func continuingWaitsForTheOtherDependencies() {
        var job = plan([Self.two[0], Self.two[1], Ticket(id: "T03", title: "c", dependsOn: ["T01", "T02"])])
        _ = job.apply(.approved(stageID: "ticket"))
        _ = job.apply(.ticketCancelled(ticketID: "T01"))
        #expect(job.apply(.ticketContinued(ticketID: "T03")).isEmpty && job.tickets[2].status == .queued)
        #expect(job.apply(.ticketMerged(ticketID: "T02")) == [.runTicketStage(ticketID: "T03", stageID: "develop", mode: .start)])
    }

    @Test func endlessTestsAskTheOwner() async {
        let operations = Recorder()
        operations.tests = { _ in TestRun(command: "x", passed: false, output: "", timedOut: true) }
        let runner = runner(plan([Self.two[0]]), operations)
        runner.send(.approved(stageID: "ticket"))
        await runner.waitUntilIdle()
        guard case .needsOwner(.agentError(let text)) = runner.job.tickets[0].status else { Issue.record("harusnya menunggu pemilik"); return }
        #expect(text.contains("15 menit") && operations.calls.count { $0.hasPrefix("open") } == 2)
    }

    @Test func launchStoppedWhilePreparingNeverStarts() async {
        let operations = Recorder(), stops = Counter()
        operations.app = { LaunchedApp(lines: AsyncStream { _ in }, address: AsyncStream { _ in }) { _ = stops.next() } }
        let runner = runner(plan([Self.two[0]]), operations)
        let launch = Task { await runner.launch() }
        await waitFor { runner.launching != nil }
        runner.stopLaunched()
        #expect(await launch.value == nil)
        #expect(runner.launched == nil && stops.next() == 2)
    }
}

private final class Counter: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0
    private var stored: [[String]] = []
    func next() -> Int { lock.withLock { count += 1; return count } }
    func findings(_ items: [String]) { lock.withLock { stored.append(items) } }
    var seen: [[String]] { lock.withLock { stored } }
}

private extension Job {
    /// Pekerjaan yang sama, tetapi di folder nyata.
    init(copying job: Job, folder: String) {
        var object = try! JSONSerialization.jsonObject(with: JSONEncoder().encode(job)) as! [String: Any]
        object["folder"] = folder
        self = try! JSONDecoder().decode(Job.self, from: JSONSerialization.data(withJSONObject: object))
    }
}
