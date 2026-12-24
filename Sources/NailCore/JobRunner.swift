import Foundation
import Observation

public struct ChatMessage: Identifiable, Sendable {
    public let id: UUID
    public let fromOwner: Bool
    public var text: String

    public init(id: UUID = UUID(), fromOwner: Bool, text: String) {
        self.id = id
        self.fromOwner = fromOwner
        self.text = text
    }
}

public struct PendingPermission: Identifiable, Sendable {
    public let id: UUID
    public let ticketID: String
    public let command: String

    public init(id: UUID, ticketID: String, command: String) {
        self.id = id
        self.ticketID = ticketID
        self.command = command
    }
}

/// Satu baris di log aktivitas, terikat ke jalan yang menghasilkannya.
public struct ActivityEntry: Identifiable, Equatable, Sendable {
    public let id: UUID
    /// Id `RunRecord`-nya.
    public let runID: UUID
    public let at: Date
    public let text: String
    /// Agent bertanya kepada pemilik, mis. minta izin.
    public let isQuestion: Bool

    public init(id: UUID = UUID(), runID: UUID, at: Date, text: String, isQuestion: Bool = false) {
        self.id = id
        self.runID = runID
        self.at = at
        self.text = text
        self.isQuestion = isQuestion
    }
}

/// Pekerjaan yang bukan agent: git dan tes. Demo memakai `FakeOperations`; git asli di rencana 3.
public protocol JobOperations: Sendable {
    /// `false` berarti konflik.
    func mergeTicket(_ ticketID: String, job: Job) async -> Bool
    func runCombinedTests(job: Job) async -> CombinedTests
    func mergeToMain(job: Job) async
}

public struct FakeOperations: JobOperations {
    public init() {}
    public func mergeTicket(_ ticketID: String, job: Job) async -> Bool { true }
    public func runCombinedTests(job: Job) async -> CombinedTests {
        CombinedTests(passed: true, summary: "Semua tes lulus")
    }
    public func mergeToMain(job: Job) async {}
}

@MainActor @Observable
public final class JobRunner: Identifiable {
    public let id: UUID
    public private(set) var job: Job
    public private(set) var chats: [String: [ChatMessage]] = [:]
    /// Log per ticket atau tahap, urut waktu.
    public private(set) var log: [String: [ActivityEntry]] = [:]
    /// Setiap tahap yang benar-benar dijalankan agent, urut mulainya.
    public private(set) var records: [RunRecord]
    /// Awal tunggu yang belum dijawab pemilik, menurut id catatan.
    public private(set) var openWaits: [UUID: Date] = [:]
    public private(set) var permissions: [PendingPermission] = []
    /// Id tahap yang sedang dikerjakan agent.
    public private(set) var thinking: Set<String> = []
    /// Draf terakhir per tahap Percakapan, dipakai tombol Lanjut dan panel draf.
    public private(set) var drafts: [String: String] = [:]

    private let adapters: [AgentID: any AgentAdapter]
    private let slots: AgentSlots
    private let operations: any JobOperations
    private var runs: [UUID: Task<Void, Never>] = [:]
    private var targets: [UUID: RunTarget] = [:]
    private var sessions: [String: String] = [:]
    /// Agent yang meminta izin, menurut id izinnya.
    private var permissionAgents: [UUID: AgentID] = [:]
    /// Jalan yang meminta izin, menurut id izinnya.
    private var permissionRuns: [UUID: UUID] = [:]
    private let clock: () -> Date

    private enum RunTarget: Equatable {
        case stage(stageID: String)
        case ticket(ticketID: String, stageID: String)
        case side

        var stageKey: String? {
            switch self {
            case .stage(let id): id
            case .ticket(_, let stageID): stageID
            case .side: nil
            }
        }
    }

    public init(job: Job, adapters: [AgentID: any AgentAdapter], slots: AgentSlots,
                operations: any JobOperations, records: [RunRecord] = [],
                clock: @escaping () -> Date = { Date() }) {
        self.id = job.id
        self.job = job
        self.adapters = adapters
        self.slots = slots
        self.operations = operations
        self.records = records
        self.clock = clock
    }

    /// Teks aktivitas tanpa pertanyaan, per ticket atau tahap.
    public var activity: [String: [String]] {
        log.compactMapValues { entries in
            let lines = entries.filter { !$0.isQuestion }.map(\.text)
            return lines.isEmpty ? nil : lines
        }
    }

    public func send(_ event: JobEvent) {
        // Event yang ditolak Job tidak boleh menghentikan run yang masih berjalan.
        switch event {
        case .skipped(let stageID):
            let wasSkipped = job.stageStatus[stageID] == .skipped
            let effects = job.apply(event)
            if !wasSkipped, job.stageStatus[stageID] == .skipped { cancelRuns(at: stageID) }
            dispatch(effects)

        case .stageRerun(let stageID):
            let before = job.stageStatus[stageID]
            let effects = job.apply(event)
            if job.stageStatus[stageID] != before { cancelRuns(at: stageID) }
            dispatch(effects)

        case .ticketCancelled(let ticketID), .ticketRetried(let ticketID):
            let before = ticketStatus(ticketID)
            let effects = job.apply(event)
            if let before, before != ticketStatus(ticketID) { cancel(ticket: ticketID) }
            dispatch(effects)

        default:
            apply(event)
        }
    }

    /// Menambahkan pesan pemilik dan meminta agent menjawab. Teks kosong dan pesan
    /// saat agent masih menjawab diabaikan, supaya percakapan tidak punya dua run.
    /// Mengembalikan `false` kalau pesannya tidak masuk; tampilan memakai itu untuk
    /// tidak mengosongkan teks yang sedang diketik.
    @discardableResult
    public func say(_ text: String, stageID: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !thinking.contains(stageID) else { return false }
        chats[stageID, default: []].append(ChatMessage(fromOwner: true, text: trimmed))
        guard let stage = job.stage(stageID), stage.kind == .conversation,
              job.stageStatus[stageID] == .waitingOwner else { return true }
        startRun(stageID: stageID, ticketID: nil, message: trimmed)
        return true
    }

    /// Tombol Lanjut memakai draf terakhir dari agent.
    public func acceptConversation(stageID: String) {
        guard !thinking.contains(stageID),
              let draft = drafts[stageID], !draft.isEmpty else { return }
        send(.conversationAccepted(stageID: stageID, draft: draft))
    }

    public func answer(_ permission: PendingPermission, _ decision: PermissionDecision) {
        permissions.removeAll { $0.id == permission.id }
        // Jawaban harus ke agent yang meminta izin, bukan ke agent pengganti tahap itu.
        let agent = permissionAgents.removeValue(forKey: permission.id)
            ?? job.tickets.first { $0.id == permission.ticketID }?
                .currentStageID.flatMap(job.stage)?.agent
        if let runID = permissionRuns.removeValue(forKey: permission.id) { closeWait(runID) }
        apply(.permissionAnswered(ticketID: permission.ticketID))
        guard let agent, let adapter = adapters[agent] else { return }
        Task { await adapter.answer(permission: permission.id, decision) }
    }

    public func changeAgent(_ agent: AgentID, stageID: String) {
        send(.agentChanged(stageID: stageID, agent))
    }

    /// Menyimpan alur milik pekerjaan ini. `Job` menolak perubahan pada tahap yang
    /// sudah mulai, jadi layar mengubah salinan dan menampilkan alasan penolakannya.
    public func editWorkflow(_ workflow: Workflow) throws(WorkflowEditError) {
        try job.editWorkflow(workflow)
    }

    /// Untuk tes dan demo: menunggu sampai tidak ada yang berjalan.
    public func waitUntilIdle() async {
        while !runs.isEmpty {
            await Task.yield()
            try? await Task.sleep(for: .milliseconds(1))
        }
    }

    func seedChats(_ value: [String: [ChatMessage]], drafts: [String: String] = [:]) {
        chats = value
        self.drafts.merge(drafts) { _, new in new }
    }

    // MARK: - Menjalankan effect

    private func apply(_ event: JobEvent) {
        dispatch(job.apply(event))
    }

    private func dispatch(_ effects: [JobEffect]) {
        for effect in effects {
            switch effect {
            case .runStage(let stageID):
                startRun(stageID: stageID, ticketID: nil, message: nil)
            case .runTicketStage(let ticketID, let stageID):
                startRun(stageID: stageID, ticketID: ticketID, message: nil)
            case .mergeTicket(let ticketID):
                startSide { runner in
                    let merged = await runner.operations.mergeTicket(ticketID, job: runner.job)
                    runner.apply(merged ? .ticketMerged(ticketID: ticketID)
                                        : .ticketConflicted(ticketID: ticketID))
                }
            case .runCombinedTests:
                startSide { runner in
                    let result = await runner.operations.runCombinedTests(job: runner.job)
                    runner.apply(.combinedTestsFinished(result))
                }
            case .mergeToMain:
                startSide { runner in await runner.operations.mergeToMain(job: runner.job) }
            }
        }
    }

    private func startRun(stageID: String, ticketID: String?, message: String?) {
        guard let stage = job.stage(stageID) else { return }
        guard let adapter = adapters[stage.agent] else {
            if let ticketID {
                apply(.ticketFailed(ticketID: ticketID, .notInstalled))
            } else {
                apply(.stageFailed(stageID: stageID, .notInstalled))
            }
            return
        }
        let ticket = ticketID.flatMap { id in job.tickets.first { $0.id == id } }
        let talks = stage.kind == .conversation
        let request = AgentRequest(
            jobID: job.id, stage: stage, ticket: ticket, request: job.request,
            documents: job.documents,
            sessionID: talks ? sessions[stageID] : nil,
            message: talks ? message : nil)
        let target: RunTarget = ticketID.map { .ticket(ticketID: $0, stageID: stageID) } ?? .stage(stageID: stageID)
        spawn(request, adapter: adapter, target: target)
    }

    private func spawn(_ request: AgentRequest, adapter: any AgentAdapter, target: RunTarget) {
        let runID = request.runID
        targets[runID] = target
        refreshThinking()
        runs[runID] = Task { [weak self] in
            guard let self else { return }
            do {
                try await slots.acquire()
            } catch {
                finish(runID)
                return
            }
            // Ticket baru berjalan setelah dapat giliran agent, bukan saat menunggu slot.
            if let ticketID = request.ticket?.id {
                apply(.ticketStarted(ticketID: ticketID, stageID: request.stage.id))
                guard job.tickets.first(where: { $0.id == ticketID })?.status
                        == .running(stageID: request.stage.id) else {
                    await slots.release()
                    finish(runID)
                    return
                }
            }
            records.append(RunRecord(id: runID, jobID: job.id, ticketID: request.ticket?.id,
                                     stageID: request.stage.id, stageName: request.stage.name,
                                     agent: request.stage.agent, start: clock()))
            var settled = false
            for await event in adapter.run(request) {
                if Task.isCancelled || runs[runID] == nil { break }
                settled = handle(event, request: request)
                if settled { break }
            }
            if !Task.isCancelled, !settled, runs[runID] != nil {
                failed(request, .interrupted)
            }
            await slots.release()
            finish(runID)
        }
    }

    private func startSide(_ body: @escaping @MainActor (JobRunner) async -> Void) {
        let runID = UUID()
        targets[runID] = .side
        runs[runID] = Task { [weak self] in
            guard let self else { return }
            await body(self)
            finish(runID)
        }
    }

    /// Mengembalikan `true` kalau run sudah selesai, sehingga pembacaan stream berhenti.
    private func handle(_ event: AgentEvent, request: AgentRequest) -> Bool {
        switch event {
        case .session(let id):
            sessions[request.stage.id] = id
            return false
        case .text(let text):
            if request.stage.kind == .conversation, request.ticket == nil {
                chats[request.stage.id, default: []].append(ChatMessage(fromOwner: false, text: text))
            } else {
                addActivity(text, request: request)
            }
            return false
        case .activity(let line):
            addActivity(line, request: request)
            return false
        case .permission(let id, let command):
            guard let ticket = request.ticket else { return false }
            permissions.append(PendingPermission(id: id, ticketID: ticket.id, command: command))
            permissionAgents[id] = request.stage.agent
            permissionRuns[id] = request.runID
            openWaits[request.runID] = clock()
            log[ticket.id, default: []].append(ActivityEntry(
                runID: request.runID, at: clock(), text: command, isQuestion: true))
            apply(.permissionNeeded(ticketID: ticket.id, command: command))
            return false
        case .finished(let result):
            finish(result, request: request)
            return true
        case .failed(let failure):
            failed(request, failure)
            return true
        }
    }

    private func finish(_ result: AgentResult, request: AgentRequest) {
        if case .verdict(false, _, _) = result {
            close(request.runID, .checkFailed)
        } else {
            close(request.runID, .succeeded)
        }
        switch result {
        case .conversation(let reply, let draft):
            chats[request.stage.id, default: []].append(ChatMessage(fromOwner: false, text: reply))
            drafts[request.stage.id] = draft
        case .document(let text):
            apply(.documentReady(stageID: request.stage.id, text: text))
        case .tickets(let tickets, let points):
            apply(.ticketsProposed(tickets, specPoints: points))
        case .work(let files):
            if !files.isEmpty {
                addActivity(files.count == 1 ? "Mengubah 1 file" : "Mengubah \(files.count) file",
                            request: request)
            }
            guard let ticket = request.ticket else { return }
            apply(.workFinished(ticketID: ticket.id, stageID: request.stage.id))
        case .verdict(let passed, let report, let findings):
            if !report.isEmpty { addActivity(report, request: request) }
            guard let ticket = request.ticket else { return }
            apply(.checkFinished(ticketID: ticket.id, stageID: request.stage.id,
                                 passed: passed, findings: findings))
        }
    }

    private func failed(_ request: AgentRequest, _ failure: AgentFailure) {
        close(request.runID, .failed)
        if let ticket = request.ticket {
            apply(.ticketFailed(ticketID: ticket.id, failure))
        } else {
            apply(.stageFailed(stageID: request.stage.id, failure))
        }
    }

    private func addActivity(_ line: String, request: AgentRequest) {
        log[request.ticket?.id ?? request.stage.id, default: []].append(
            ActivityEntry(runID: request.runID, at: clock(), text: line))
    }

    private func cancelRuns(where matches: (RunTarget) -> Bool) {
        for (runID, target) in targets where matches(target) {
            runs[runID]?.cancel()
        }
    }

    private func cancelRuns(at stageID: String) {
        cancelRuns { target in
            if case .stage(let id) = target { id == stageID } else { false }
        }
    }

    /// Menghentikan pekerjaan ticket dan membuang permintaan izinnya.
    private func cancel(ticket ticketID: String) {
        cancelRuns { target in
            if case .ticket(let id, _) = target { return id == ticketID }
            return false
        }
        dropPermissions(for: ticketID)
    }

    private func ticketStatus(_ ticketID: String) -> TicketStatus? {
        job.tickets.first { $0.id == ticketID }?.status
    }

    private func dropPermissions(for ticketID: String) {
        for id in permissions.filter({ $0.ticketID == ticketID }).map(\.id) {
            permissionAgents[id] = nil
            permissionRuns[id] = nil
        }
        permissions.removeAll { $0.ticketID == ticketID }
    }

    /// Menutup catatan jalan sekali saja; penutupan kedua diabaikan.
    private func close(_ runID: UUID, _ outcome: RunRecord.Outcome) {
        closeWait(runID)
        guard let index = records.lastIndex(where: { $0.id == runID }), records[index].end == nil else { return }
        records[index].end = clock()
        records[index].outcome = outcome
    }

    private func closeWait(_ runID: UUID) {
        guard let since = openWaits.removeValue(forKey: runID),
              let index = records.lastIndex(where: { $0.id == runID }) else { return }
        records[index].waits.append(span(since, clock()))
    }

    private func finish(_ runID: UUID) {
        // Jalan yang belum ditutup di sini berarti dibatalkan.
        close(runID, .cancelled)
        runs[runID] = nil
        targets[runID] = nil
        refreshThinking()
    }

    private func refreshThinking() {
        thinking = Set(targets.values.compactMap(\.stageKey))
    }
}
