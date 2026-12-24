import Foundation
import Testing
@testable import NailCore

// MARK: - Alat tes

private final class Counter: @unchecked Sendable {
    private let lock = NSLock()
    private var active = 0
    private(set) var peak = 0
    private(set) var total = 0

    func enter() {
        lock.lock(); defer { lock.unlock() }
        active += 1
        total += 1
        peak = max(peak, active)
    }
    func exit() {
        lock.lock(); defer { lock.unlock() }
        active -= 1
    }
}

private final class Flag: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: Bool
    init(_ value: Bool) { stored = value }
    var value: Bool {
        get { lock.lock(); defer { lock.unlock() }; return stored }
        set { lock.lock(); defer { lock.unlock() }; stored = newValue }
    }
}

private final class RequestLog: @unchecked Sendable {
    private let lock = NSLock()
    private var entries: [(stageID: String, sessionID: String?, message: String?)] = []

    func add(_ request: AgentRequest) {
        lock.lock(); defer { lock.unlock() }
        entries.append((request.stage.id, request.sessionID, request.message))
    }
    var all: [(stageID: String, sessionID: String?, message: String?)] {
        lock.lock(); defer { lock.unlock() }; return entries
    }
}

/// Membungkus adapter dan mencatat berapa run yang benar-benar berjalan bersamaan.
private final class CountingAdapter: AgentAdapter, @unchecked Sendable {
    let id: AgentID = .claude
    private let inner: FakeAdapter
    private let counter: Counter

    init(inner: FakeAdapter, counter: Counter) {
        self.inner = inner
        self.counter = counter
    }

    func health() async -> AgentHealth { await inner.health() }

    func run(_ request: AgentRequest) -> AsyncStream<AgentEvent> {
        let stream = inner.run(request)
        counter.enter()
        return AsyncStream { continuation in
            let task = Task {
                for await event in stream { continuation.yield(event) }
                counter.exit()
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    func answer(permission id: UUID, _ decision: PermissionDecision) async {
        await inner.answer(permission: id, decision)
    }
}

@Sendable private func standardScript(_ request: AgentRequest) -> [FakeStep] {
    switch request.stage.kind {
    case .conversation:
        [.init(event: .finished(.conversation(reply: "Baik, saya catat.",
                                             draft: "# \(request.stage.name)\n\nIsi draf.")))]
    case .document:
        [.init(event: .finished(.document("# \(request.stage.name)\n\nIsi dokumen.")))]
    case .ticketSplit:
        [.init(event: .finished(.tickets(
            [Ticket(id: "T01", title: "Login"), Ticket(id: "T02", title: "Bayar")], specPoints: [])))]
    case .work:
        [.init(event: .activity("Menjalankan tes cepat")),
         .init(event: .finished(.work(changedFiles: ["Sources/Login.swift"])))]
    case .check:
        [.init(event: .finished(.verdict(passed: true, report: "Lulus", findings: [])))]
    default:
        []
    }
}

private func featureJob() -> Job {
    Job(project: "nail", title: "Pembayaran QRIS",
        request: "Tambahkan pembayaran QRIS", workflow: Workflow.builtIns[0])
}

/// Pekerjaan yang sudah sampai tahap Ticket dan menunggu persetujuan daftar ticket.
private func proposedJob(_ plan: [Ticket]) -> Job {
    var job = featureJob()
    _ = job.apply(.start)
    _ = job.apply(.conversationAccepted(stageID: "brainstorm", draft: "# Ide"))
    _ = job.apply(.conversationAccepted(stageID: "grill", draft: "# Grill"))
    _ = job.apply(.documentReady(stageID: "spec", text: "# Spec"))
    _ = job.apply(.approved(stageID: "spec"))
    _ = job.apply(.skipped(stageID: "desain-ui"))
    _ = job.apply(.ticketsProposed(plan, specPoints: []))
    return job
}

/// Menunggu syarat tanpa memakai waitUntilIdle, untuk keadaan yang memang tidak pernah diam.
@MainActor
private func waitFor(_ condition: @MainActor () -> Bool) async {
    for _ in 0..<2_000 {
        if condition() { return }
        await Task.yield()
        try? await Task.sleep(for: .milliseconds(1))
    }
}

// MARK: - Tes

@MainActor @Test func demoFeatureRunsToMerge() async {
    let adapter = FakeAdapter(script: standardScript)
    let runner = JobRunner(job: featureJob(), adapters: [.claude: adapter],
                           slots: AgentSlots(), operations: FakeOperations())
    runner.send(.start)
    await runner.waitUntilIdle()
    runner.say("Ide: pembayaran QRIS", stageID: "brainstorm")
    await runner.waitUntilIdle()
    runner.acceptConversation(stageID: "brainstorm")
    await runner.waitUntilIdle()
    runner.acceptConversation(stageID: "grill")
    await runner.waitUntilIdle()
    runner.send(.approved(stageID: "spec"))
    await runner.waitUntilIdle()
    runner.send(.skipped(stageID: "desain-ui"))
    await runner.waitUntilIdle()
    runner.send(.approved(stageID: "ticket"))
    await runner.waitUntilIdle()
    #expect(runner.job.stageStatus["coba"] == .waitingOwner)
    runner.send(.approved(stageID: "coba"))
    await runner.waitUntilIdle()
    runner.send(.approved(stageID: "catat"))
    await runner.waitUntilIdle()
    runner.send(.mergeConfirmed)
    await runner.waitUntilIdle()
    #expect(runner.job.phase == .merged)
    #expect(runner.job.tickets.count == 2 && runner.job.tickets.allSatisfy { $0.status == .merged })
}

@MainActor @Test func neverExceedsLimit() async {
    let counter = Counter()
    let inner = FakeAdapter { request in
        switch request.stage.kind {
        case .work: [.init(delay: .milliseconds(20), event: .finished(.work(changedFiles: [])))]
        case .check: [.init(delay: .milliseconds(5),
                            event: .finished(.verdict(passed: true, report: "Lulus", findings: [])))]
        default: []
        }
    }
    let plan = (1...6).map { Ticket(id: String(format: "T%02d", $0), title: "Tiket \($0)") }
    let runner = JobRunner(job: proposedJob(plan),
                           adapters: [.claude: CountingAdapter(inner: inner, counter: counter)],
                           slots: AgentSlots(limit: 2), operations: FakeOperations())
    runner.send(.approved(stageID: "ticket"))
    await runner.waitUntilIdle()
    #expect(counter.peak == 2)
    #expect(runner.job.tickets.count == 6 && runner.job.tickets.allSatisfy { $0.status == .merged })
}

@MainActor @Test func streamEndingWithoutResultAsksOwner() async {
    let broken = Flag(true)
    let adapter = FakeAdapter { request in
        if request.stage.kind == .work && broken.value { return [.init(event: .activity("mulai"))] }
        return standardScript(request)
    }
    let job = Job(project: "nail", title: "Tombol login mati",
                  request: "Perbaiki tombol login", workflow: Workflow.builtIns[2])
    let runner = JobRunner(job: job, adapters: [.claude: adapter],
                           slots: AgentSlots(), operations: FakeOperations())
    runner.send(.start)
    await runner.waitUntilIdle()
    #expect(runner.job.tickets[0].status == .needsOwner(.interrupted))
    broken.value = false
    runner.send(.ticketRetried(ticketID: "T01"))
    await runner.waitUntilIdle()
    #expect(runner.job.tickets[0].status == .merged)
}

@MainActor @Test func cancelledRunCannotChangeTheTicket() async {
    let adapter = FakeAdapter { request in
        switch request.stage.kind {
        case .work: [.init(delay: .milliseconds(50), event: .finished(.work(changedFiles: [])))]
        default: standardScript(request)
        }
    }
    let plan = [Ticket(id: "T01", title: "a"), Ticket(id: "T02", title: "b")]
    let runner = JobRunner(job: proposedJob(plan), adapters: [.claude: adapter],
                           slots: AgentSlots(limit: 1), operations: FakeOperations())
    runner.send(.approved(stageID: "ticket"))
    await waitFor { runner.job.tickets[0].status == .running(stageID: "develop") }
    runner.send(.ticketCancelled(ticketID: "T01"))
    await waitFor { runner.job.tickets[1].status == .merged }
    #expect(runner.job.tickets[0].status == .cancelled)
    #expect(runner.job.tickets[1].status == .merged)
}

@MainActor @Test func permissionPausesOnlyThatTicket() async {
    let id = UUID()
    let adapter = FakeAdapter { request in
        if request.stage.kind == .work && request.ticket?.id == "T01" {
            return [.init(event: .permission(id: id, command: "npm publish")),
                    .init(event: .finished(.work(changedFiles: [])))]
        }
        return standardScript(request)
    }
    let plan = [Ticket(id: "T01", title: "a"), Ticket(id: "T02", title: "b")]
    let runner = JobRunner(job: proposedJob(plan), adapters: [.claude: adapter],
                           slots: AgentSlots(), operations: FakeOperations())
    runner.send(.approved(stageID: "ticket"))
    await waitFor { runner.permissions.count == 1 && runner.job.tickets[1].status == .merged }
    #expect(runner.job.tickets[0].status == .needsOwner(.permission("npm publish")))
    #expect(runner.permissions.first?.command == "npm publish")
    runner.answer(runner.permissions[0], .once)
    await runner.waitUntilIdle()
    #expect(runner.job.tickets[0].status == .merged)
}

@MainActor @Test func deniedPermissionContinuesRun() async {
    let id = UUID()
    let adapter = FakeAdapter { request in
        if request.stage.kind == .work && request.ticket?.id == "T01" {
            return [.init(event: .permission(id: id, command: "npm publish")),
                    .init(event: .finished(.work(changedFiles: [])))]
        }
        return standardScript(request)
    }
    let plan = [Ticket(id: "T01", title: "a"), Ticket(id: "T02", title: "b")]
    let runner = JobRunner(job: proposedJob(plan), adapters: [.claude: adapter],
                           slots: AgentSlots(), operations: FakeOperations())
    runner.send(.approved(stageID: "ticket"))
    await waitFor { runner.permissions.count == 1 }
    runner.answer(runner.permissions[0], .deny)
    await runner.waitUntilIdle()
    #expect(runner.job.tickets[0].status == .merged)
    #expect(await adapter.decision(for: id) == .deny)
}

@MainActor @Test func reviewGetsNoChatHistory() async {
    let log = RequestLog()
    let adapter = FakeAdapter { request in
        log.add(request)
        return standardScript(request)
    }
    let job = Job(project: "nail", title: "Tombol login mati",
                  request: "Perbaiki tombol login", workflow: Workflow.builtIns[2])
    let runner = JobRunner(job: job, adapters: [.claude: adapter],
                           slots: AgentSlots(), operations: FakeOperations())
    runner.send(.start)
    await runner.waitUntilIdle()
    let review = log.all.first { $0.stageID == "review" }
    #expect(review != nil && review?.sessionID == nil && review?.message == nil)
}

@MainActor @Test func blankMessageIsIgnored() async {
    let counter = Counter()
    let runner = JobRunner(job: featureJob(),
                           adapters: [.claude: CountingAdapter(inner: FakeAdapter { _ in [] }, counter: counter)],
                           slots: AgentSlots(), operations: FakeOperations())
    runner.send(.start)
    await runner.waitUntilIdle()
    let callsBefore = counter.total
    runner.say("   ", stageID: "brainstorm")
    await runner.waitUntilIdle()
    #expect(runner.chats["brainstorm"] == nil)
    #expect(counter.total == callsBefore)
}

@MainActor @Test func missingAdapterReportsNotInstalled() async {
    let runner = JobRunner(job: featureJob(), adapters: [:],
                           slots: AgentSlots(), operations: FakeOperations())
    runner.send(.start)
    await runner.waitUntilIdle()
    #expect(runner.job.stageStatus["brainstorm"] == .failed("Claude belum terpasang"))
}

@MainActor @Test func demoDataGivesFourLiveJobs() async {
    let runners = DemoData.runners(speed: 0)
    #expect(runners.count == 4)
    #expect(runners[0].job.tickets.count == 4)
    #expect(runners[1].chats["grill"]?.count == 5)
    #expect(runners[2].job.stageStatus["coba"] == .waitingOwner)
    #expect(runners[2].job.combinedTests?.passed == false)
    #expect(runners[3].job.phase == .completed)
    await waitFor { !runners[0].permissions.isEmpty || runners[0].job.tickets.contains { $0.status == .merged } }
}
