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
        // Lama, tetapi pembatalan memotongnya, jadi tidak pernah selesai sendiri di tengah tes.
        case .work where request.ticket?.id == "T01": [.init(delay: .seconds(30), event: .finished(.work(changedFiles: [])))]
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
            return [.init(event: .permission(id: id, .command("npm publish"))),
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
    #expect(runner.permissions.first?.ask == .command("npm publish"))
    runner.answer(runner.permissions[0], .once)
    await runner.waitUntilIdle()
    #expect(runner.job.tickets[0].status == .merged)
}

@MainActor @Test func deniedPermissionContinuesRun() async {
    let id = UUID()
    let adapter = FakeAdapter { request in
        if request.stage.kind == .work && request.ticket?.id == "T01" {
            return [.init(event: .permission(id: id, .command("npm publish"))),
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

@MainActor @Test func draftsAreReadableByTheView() async {
    let runner = JobRunner(job: featureJob(), adapters: [.claude: FakeAdapter(script: standardScript)],
                           slots: AgentSlots(), operations: FakeOperations())
    runner.send(.start)
    await runner.waitUntilIdle()
    #expect(runner.drafts["brainstorm"] == "# Brainstorm\n\nIsi draf.")
}

/// Selama agent masih menjawab, Lanjut dan pesan baru tidak boleh diproses.
@MainActor @Test func acceptAndReplyWaitForTheAgent() async {
    let runner = JobRunner(job: featureJob(), adapters: [.claude: FakeAdapter { request in
        if request.stage.kind == .conversation {
            return [.init(delay: .milliseconds(120),
                          event: .finished(.conversation(reply: "Saya tulis.", draft: "# Draf")))]
        }
        return standardScript(request)
    }], slots: AgentSlots(), operations: FakeOperations())
    runner.send(.start)
    await waitFor { runner.thinking.contains("brainstorm") }
    runner.acceptConversation(stageID: "brainstorm")
    runner.say("Pesan kedua", stageID: "brainstorm")
    #expect(runner.job.stageStatus["brainstorm"] == .waitingOwner)
    #expect(runner.job.documents["brainstorm"] == nil)
    #expect(runner.chats["brainstorm"]?.contains { $0.fromOwner } != true)
    await runner.waitUntilIdle()
    #expect(runner.drafts["brainstorm"] == "# Draf")
}

@MainActor @Test func demoDataGivesFourLiveJobs() async {
    let runners = DemoData.runners(speed: 0)
    #expect(runners.count == 5)
    #expect(runners[0].job.tickets.count == 4)
    #expect(runners[1].chats["grill"]?.count == 5)
    #expect(runners[2].job.stageStatus["coba"] == .waitingOwner)
    #expect(runners[2].job.combinedTests?.passed == false)
    #expect(runners[3].job.phase == .completed)
    await waitFor { !runners[0].permissions.isEmpty || runners[0].job.tickets.contains { $0.status == .merged } }
}

// MARK: - Perbaikan pelari

/// Ulangi berlaku untuk ticket yang menunggu pemilik: run lama dihentikan dan
/// permintaan izinnya hilang, lalu ticket dikerjakan sekali lagi.
@MainActor @Test func retryStopsTheWaitingRun() async {
    let permit = UUID()
    let asked = Flag(true)
    let adapter = FakeAdapter { request in
        if request.stage.kind == .work, asked.value {
            asked.value = false
            return [.init(event: .permission(id: permit, .command("npm publish"))),
                    .init(event: .finished(.work(changedFiles: [])))]
        }
        return standardScript(request)
    }
    let job = Job(project: "nail", title: "Tombol login mati",
                  request: "Tombol login tidak bereaksi", workflow: Workflow.builtIns[2])
    let runner = JobRunner(job: job, adapters: [.claude: adapter],
                           slots: AgentSlots(limit: 1), operations: FakeOperations())
    runner.send(.start)
    await waitFor { runner.permissions.count == 1 }
    runner.send(.ticketRetried(ticketID: "T01"))
    await waitFor { runner.job.tickets[0].status == .merged }
    #expect(runner.permissions.isEmpty)
    #expect(runner.job.tickets[0].status == .merged)
}

/// Ticket yang menunggu giliran agent masih antre, bukan berjalan.
@MainActor @Test func ticketWaitsForASlotBeforeStarting() async {
    let adapter = FakeAdapter { request in
        if request.stage.kind == .work {
            return [.init(delay: .milliseconds(150), event: .finished(.work(changedFiles: [])))]
        }
        return standardScript(request)
    }
    let plan = [Ticket(id: "T01", title: "a"), Ticket(id: "T02", title: "b")]
    let runner = JobRunner(job: proposedJob(plan), adapters: [.claude: adapter],
                           slots: AgentSlots(limit: 1), operations: FakeOperations())
    runner.send(.approved(stageID: "ticket"))
    await waitFor { runner.job.tickets.contains { $0.status == .running(stageID: "develop") } }
    let statuses = runner.job.tickets.map(\.status)
    #expect(statuses.filter { $0 == .running(stageID: "develop") }.count == 1)
    #expect(runner.job.tickets.contains { $0.currentStageID == "develop" && $0.status == .queued })
    await runner.waitUntilIdle()
    #expect(runner.job.tickets.allSatisfy { $0.status == .merged })
}

/// Jawaban izin dikirim ke agent yang memintanya, bukan ke agent pengganti.
@MainActor @Test func permissionAnswerGoesToTheAskingAgent() async {
    let permit = UUID()
    let asking = Flag(true)
    let claude = FakeAdapter { request in
        if request.stage.kind == .work, request.ticket?.id == "T01", asking.value {
            asking.value = false
            return [.init(event: .permission(id: permit, .command("npm publish"))),
                    .init(event: .finished(.work(changedFiles: [])))]
        }
        return standardScript(request)
    }
    let codex = FakeAdapter(id: .codex, script: standardScript)
    let job = Job(project: "nail", title: "Tombol login mati",
                  request: "Tombol login tidak bereaksi", workflow: Workflow.builtIns[2])
    let runner = JobRunner(job: job, adapters: [.claude: claude, .codex: codex],
                           slots: AgentSlots(), operations: FakeOperations())
    runner.send(.start)
    await waitFor { runner.permissions.count == 1 }
    runner.changeAgent(.codex, stageID: "develop")
    runner.answer(runner.permissions[0], .once)
    await waitFor { runner.job.tickets[0].status == .merged }
    #expect(await claude.decision(for: permit) == .once)
    #expect(await codex.decision(for: permit) == nil)
    #expect(runner.job.tickets[0].status == .merged)
}

/// Ulangi saat tahap masih berjalan ditolak Job, jadi agentnya tidak boleh dihentikan.
@MainActor @Test func rerunOfRunningStageKeepsTheRun() async {
    let adapter = FakeAdapter { request in
        if request.stage.kind == .document {
            return [.init(delay: .milliseconds(30), event: .finished(.document("# Cari penyebab")))]
        }
        return standardScript(request)
    }
    let job = Job(project: "nail", title: "Tombol login mati",
                  request: "Tombol login tidak bereaksi", workflow: Workflow.builtIns[1])
    let runner = JobRunner(job: job, adapters: [.claude: adapter],
                           slots: AgentSlots(), operations: FakeOperations())
    runner.send(.start)
    #expect(runner.job.stageStatus["cari-penyebab"] == .running)
    runner.send(.stageRerun(stageID: "cari-penyebab"))
    await waitFor { runner.job.stageStatus["cari-penyebab"] != .running }
    #expect(runner.job.stageStatus["cari-penyebab"] == .waitingOwner)
    #expect(runner.job.documents["cari-penyebab"] == "# Cari penyebab")
}

/// Lewati tidak berlaku untuk tahap Pecah ticket, jadi run-nya tetap hidup.
@MainActor @Test func skipIsIgnoredWhileTheSplitRuns() async {
    let adapter = FakeAdapter { request in
        if request.stage.kind == .ticketSplit {
            return [.init(delay: .milliseconds(30),
                          event: .finished(.tickets([Ticket(id: "T01", title: "Login")], specPoints: [])))]
        }
        return standardScript(request)
    }
    let runner = JobRunner(job: featureJob(), adapters: [.claude: adapter],
                           slots: AgentSlots(), operations: FakeOperations())
    runner.send(.start)
    await runner.waitUntilIdle()
    runner.say("pecahan ticket", stageID: "brainstorm")
    await runner.waitUntilIdle()
    runner.acceptConversation(stageID: "brainstorm")
    await runner.waitUntilIdle()
    runner.acceptConversation(stageID: "grill")
    await runner.waitUntilIdle()
    runner.send(.approved(stageID: "spec"))
    await runner.waitUntilIdle()
    runner.send(.skipped(stageID: "desain-ui"))
    #expect(runner.job.stageStatus["ticket"] == .running)
    runner.send(.skipped(stageID: "ticket"))
    await waitFor { runner.job.stageStatus["ticket"] != .running }
    #expect(runner.job.stageStatus["ticket"] == .waitingOwner)
    #expect(runner.job.tickets.map(\.id) == ["T01"])
}

// MARK: - Mengubah alur pekerjaan

/// Layar "Ubah alur" menyimpan lewat JobRunner, dan mesin menolak perubahan pada
/// tahap yang sudah mulai dengan error yang bisa dijelaskan ke pemilik.
@MainActor @Test func runnerSavesWorkflowEditsAndRefusesStartedStages() throws {
    let runner = JobRunner(job: featureJob(), adapters: [:],
                           slots: AgentSlots(), operations: FakeOperations())
    runner.send(.start)

    var copy = runner.job.workflow
    copy.stages[2].name = "Spesifikasi"
    try runner.editWorkflow(copy)
    #expect(runner.job.stage("spec")?.name == "Spesifikasi")

    copy.stages.removeFirst()
    #expect(throws: WorkflowEditError.changesStartedStage("brainstorm")) {
        try runner.editWorkflow(copy)
    }
}

@MainActor @Test func raisingTheLimitStartsQueuedDemoWork() async throws {
    let slots = AgentSlots(limit: 1)
    try await slots.acquire()
    let runners = DemoData.runners(speed: 0, slots: slots)
    func progressed() -> Bool {
        !runners[0].permissions.isEmpty || runners[0].job.tickets.contains { $0.status == .merged }
    }
    try await Task.sleep(for: .milliseconds(50))
    #expect(!progressed())
    await slots.setLimit(2)
    await waitFor { progressed() }
    #expect(progressed())
}

@Test func loweringTheLimitQueuesTheNextAgent() async throws {
    let slots = AgentSlots(limit: 2)
    try await slots.acquire()
    try await slots.acquire()
    await slots.setLimit(1)
    let started = Flag(false)
    let next = Task { try await slots.acquire(); started.value = true }
    await slots.release()
    try await Task.sleep(for: .milliseconds(30))
    #expect(!started.value)
    await slots.release()
    try await next.value
    #expect(started.value)
}

/// Kuota habis di tengah percakapan: mengulang tahap harus mengirim lagi jawaban yang belum dibaca agent.
@MainActor @Test func rerunResendsTheUnansweredMessage() async {
    let log = RequestLog(), fails = Flag(false)
    let runner = JobRunner(job: featureJob(), adapters: [.claude: FakeAdapter { request in
        log.add(request)
        return fails.value ? [.init(event: .failed(.quotaExceeded))] : standardScript(request)
    }], slots: AgentSlots(), operations: FakeOperations())
    runner.send(.start)
    await runner.waitUntilIdle()
    fails.value = true
    runner.say("Hanya admin", stageID: "brainstorm")
    await runner.waitUntilIdle()
    #expect(runner.job.stageStatus["brainstorm"] == .waitingQuota)
    fails.value = false
    runner.send(.stageRerun(stageID: "brainstorm"))
    await runner.waitUntilIdle()
    #expect(log.all.map(\.message) == [nil, "Hanya admin", "Hanya admin"])
}
