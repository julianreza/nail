import Foundation

public enum StageStatus: Codable, Hashable, Sendable {
    case notStarted, running, waitingOwner, done, needsReview, skipped, waitingQuota, failed(String)
}

/// `completed`: alur tanpa tahap kode, jadi tidak ada yang digabung.
public enum JobPhase: String, Codable, Sendable {
    case active, readyToMerge, merging, merged, completed
}

/// Branch milik satu pekerjaan nyata.
public struct JobGit: Codable, Hashable, Sendable {
    /// Branch yang terbuka di folder project saat rencananya disetujui; ke sinilah hasilnya digabung.
    public var target: String
    public var base: String
    public var branch: String

    public init(target: String, base: String, branch: String) {
        self.target = target
        self.base = base
        self.branch = branch
    }
}

public struct CombinedTests: Codable, Hashable, Sendable {
    public var passed: Bool
    public var summary: String
    /// Hanya untuk layar di Mac ini.
    public var output: String?

    public init(passed: Bool, summary: String, output: String? = nil) {
        self.passed = passed
        self.summary = summary
        self.output = output
    }
}

public struct Job: Identifiable, Codable, Sendable {
    public let id: UUID
    public var project: String
    public var title: String
    public var request: String
    /// Folder project nyata, atau nil untuk pekerjaan contoh.
    public internal(set) var folder: String?
    /// Salinan alur milik pekerjaan ini; menyunting alur tidak mengubahnya.
    public private(set) var workflow: Workflow
    public private(set) var phase: JobPhase
    /// Status tahap yang bukan per ticket. Tahap per ticket dibaca dari ticket.
    public private(set) var stageStatus: [String: StageStatus]
    /// Id tahap ke isi markdown.
    public internal(set) var documents: [String: String]
    /// Id tahap ke layar desainnya, untuk tahap yang hasilnya bisa dilihat.
    public private(set) var designs: [String: [DesignScreen]] = [:]
    /// Tema pilihan pemilik; nil memakai tema asli dari agent.
    public private(set) var theme: DesignTheme?
    public private(set) var tickets: [Ticket]
    public private(set) var specPoints: [String]
    public private(set) var combinedTests: CombinedTests?
    /// Nil untuk pekerjaan contoh, dan sebelum ticket pertamanya mulai.
    public private(set) var git: JobGit?
    /// Alasan penggabungan terakhir tidak jadi.
    public private(set) var mergeProblem: String?

    public init(project: String, title: String, request: String, workflow: Workflow, folder: String? = nil,
                theme: DesignTheme? = nil) {
        self.folder = folder
        self.id = UUID()
        self.project = project
        self.title = title
        self.request = request
        self.workflow = workflow
        self.phase = .active
        self.stageStatus = [:]
        self.documents = [:]
        self.tickets = []
        self.specPoints = []
        // Tanpa tahap Desain UI, tema tidak punya tempat dipakai.
        self.theme = theme == .original || workflow.stage(Stage.designID) == nil ? nil : theme
    }

    public func stage(_ id: String) -> Stage? { workflow.stage(id) }

    /// `false` untuk pekerjaan yang dibuat tetapi belum dimulai, mis. yang dijadwalkan.
    public var hasStarted: Bool { !stageStatus.isEmpty || !tickets.isEmpty }

    /// Belum ada ticket yang dikerjakan, jadi foldernya masih bisa diganti.
    public var canMove: Bool {
        folder != nil && git == nil && phase == .active && !stageStatus.values.contains(.running)
            && tickets.allSatisfy { $0.reachedStages.isEmpty && $0.status == .queued }
    }

    /// Rencana ticket pekerjaan nyata menunggu persetujuan.
    public var isPlanSaved: Bool {
        folder != nil && workflow.stages.contains { $0.kind == .ticketSplit && stageStatus[$0.id] == .waitingOwner }
    }

    /// Permintaan untuk agent. Tema yang dipilih sejak awal ikut dikirim sampai desainnya ada, supaya
    /// gayanya direncanakan dari awal dan tidak ditanyakan lagi. Setelah itu Nail yang memakaikannya.
    var briefing: String {
        guard let theme, designs[Stage.designID] == nil else { return request }
        return "\(request)\n\nTema tampilan yang sudah dipilih pemilik, jangan ditanyakan lagi:\n\(theme.summary)"
    }

    /// Desain yang disimpan sebelum ada tema ikut disiapkan saat pekerjaannya dibuka lagi.
    mutating func prepareDesign() {
        if let screens = designs[Stage.designID] { designs[Stage.designID] = DesignTheme.prepared(screens) }
    }

    /// Tema bisa diubah selama desainnya menunggu pemilik. Di project nyata juga setelah disetujui,
    /// asalkan tidak ada tahap yang sedang berjalan.
    public var canRestyle: Bool {
        guard designs[Stage.designID] != nil, let status = stageStatus[Stage.designID] else { return false }
        if status == .waitingOwner { return true }
        return folder != nil && (status == .done || status == .needsReview) && !stageStatus.values.contains(.running)
            && tickets.allSatisfy(\.reachedStages.isEmpty)
    }

    public mutating func apply(_ event: JobEvent) -> [JobEffect] {
        switch event {
        case .start:
            guard stageStatus.isEmpty, tickets.isEmpty, let first = workflow.stages.first else { return [] }
            return first.kind.isPerTicket ? startTickets() : open(first)

        case .documentReady(let id, let text):
            guard let stage = workflow.stage(id), stage.kind == .document, stageStatus[id] == .running else { return [] }
            documents[id] = text
            guard stage.needsApproval else { return complete(id) }
            stageStatus[id] = .waitingOwner
            return []

        case .designReady(let id, let text, let screens):
            guard stageStatus[id] == .running else { return [] }
            let screens = DesignTheme.prepared(screens)
            designs[id] = screens.isEmpty ? nil : screens
            return apply(.documentReady(stageID: id, text: (theme ?? .original).document(text, screens: screens)))

        case .themeChanged(let new):
            guard canRestyle, let text = documents[Stage.designID] else { return [] }
            theme = new == .original ? nil : new
            let themed = new.document(text, screens: designs[Stage.designID] ?? [])
            guard themed != text else { return [] }
            return apply(.documentEdited(stageID: Stage.designID, text: themed))

        case .revisionRequested(let id):
            // Yang menjalankan agent adalah JobRunner, karena pesannya berisi komentar pemilik.
            guard let kind = workflow.stage(id)?.kind, kind == .document || kind == .ticketSplit,
                  stageStatus[id] == .waitingOwner || (id == Stage.designID && canRestyle) else { return [] }
            // Hasil tahap sesudahnya dibuat dari desain yang lama.
            if stageStatus[id] != .waitingOwner { markForReview(after: id) }
            stageStatus[id] = .running
            return []

        case .conversationAccepted(let id, let draft):
            guard let stage = workflow.stage(id), stage.kind == .conversation, stageStatus[id] == .waitingOwner
            else { return [] }
            documents[id] = draft
            return complete(id)

        case .ticketsProposed(let proposed, let points):
            guard let split = workflow.stages.first(where: { $0.kind == .ticketSplit }),
                  stageStatus[split.id] == .running else { return [] }
            tickets = proposed
            specPoints = points
            stageStatus[split.id] = .waitingOwner
            return []

        case .approved(let id):
            guard let stage = workflow.stage(id), stageStatus[id] == .waitingOwner,
                  [.document, .ticketSplit, .tryOut].contains(stage.kind) else { return [] }
            if stage.kind == .ticketSplit,
               checkTicketPlan(tickets, specPoints: specPoints).contains(where: \.blocksApproval) {
                return []
            }
            return complete(id)

        case .skipped(let id):
            guard let stage = workflow.stage(id),
                  [.conversation, .document, .tryOut].contains(stage.kind), canSkip(id) else { return [] }
            let wasWaiting = stageStatus[id] == .waitingOwner
            stageStatus[id] = .skipped
            // Coba yang dilewati sebelum tes gabungan hanya ditutup; Catat menunggu hasil tes.
            guard stage.kind != .tryOut || wasWaiting else { return [] }
            return proceed(after: id)

        case .documentEdited(let id, let text):
            guard documents[id] != nil else { return [] }
            documents[id] = text
            markForReview(after: id)
            return []

        case .reviewConfirmed(let id):
            guard stageStatus[id] == .needsReview else { return [] }
            // Rencana yang belum dijalankan masih perlu disetujui.
            let isPlan = workflow.stage(id)?.kind == .ticketSplit && tickets.allSatisfy(\.reachedStages.isEmpty)
            stageStatus[id] = isPlan ? .waitingOwner : .done
            return []

        case .stageRerun(let id):
            guard let stage = workflow.stage(id), !stage.kind.isPerTicket else { return [] }
            // Pecah ticket yang ticketnya sudah dijadwalkan tidak boleh diulang; daftarnya akan tertimpa.
            if stage.kind == .ticketSplit, tickets.contains(where: { !$0.reachedStages.isEmpty }) { return [] }
            switch stageStatus[id] ?? .notStarted {
            case .done, .needsReview, .waitingQuota, .failed: return reopen(stage)
            default: return []
            }

        case .stageFailed(let id, let failure):
            guard let stage = workflow.stage(id), !stage.kind.isPerTicket,
                  stageStatus[id] == .running || stageStatus[id] == .waitingOwner else { return [] }
            stageStatus[id] = failure == .quotaExceeded
                ? .waitingQuota : .failed(failure.message(agent: stage.agent))
            return []

        case .agentChanged(let id, let agent):
            guard let index = workflow.stages.firstIndex(where: { $0.id == id }) else { return [] }
            switch stageStatus[id] ?? .notStarted {
            case .notStarted, .failed, .waitingQuota: workflow.stages[index].agent = agent
            default: break
            }
            return []

        case .ticketStarted(let ticketID, let stageID):
            guard let i = ticketIndex(ticketID), tickets[i].status == .queued,
                  tickets[i].currentStageID == stageID else { return [] }
            tickets[i].status = .running(stageID: stageID)
            return []

        case .workFinished(let ticketID, let stageID, let changed):
            guard let i = ticketIndex(ticketID), tickets[i].status == .running(stageID: stageID),
                  workflow.stage(stageID)?.kind == .work else { return [] }
            // Yang diminta memperbaiki temuan boleh menilai tidak ada yang perlu diubah; Cek yang memutuskan.
            guard changed || !tickets[i].findings.isEmpty else {
                tickets[i].status = .needsOwner(.noChanges)
                return []
            }
            guard let next = nextPerTicketStage(after: stageID) else { return queueForMerge(i) }
            return schedule(i, at: next)

        case .checkFinished(let ticketID, let stageID, let passed, let findings):
            guard let i = ticketIndex(ticketID), tickets[i].status == .running(stageID: stageID),
                  workflow.stage(stageID)?.kind == .check else { return [] }
            tickets[i].findings = findings
            if passed {
                guard let next = nextPerTicketStage(after: stageID) else { return queueForMerge(i) }
                return schedule(i, at: next)
            }
            guard let work = previousWorkStage(before: stageID) else { return [] }
            let count = (tickets[i].attempts[work.id] ?? 0) + 1
            tickets[i].attempts[work.id] = count
            guard count < 3 else {
                tickets[i].status = .needsOwner(.tooManyAttempts)
                return []
            }
            return schedule(i, at: work)

        case .ticketFailed(let ticketID, let failure):
            guard let i = ticketIndex(ticketID), !tickets[i].status.isFinished else { return [] }
            let agent = tickets[i].currentStageID.flatMap(workflow.stage)?.agent ?? .claude
            guard failure == .quotaExceeded else {
                tickets[i].status = .needsOwner(failure == .interrupted ? .interrupted : .agentError(failure.message(agent: agent)))
                return []
            }
            tickets[i].status = .waitingQuota(stageID: tickets[i].currentStageID ?? "")
            // Yang masih antre akan gagal juga. Yang sedang berjalan dibiarkan, mungkin masih sempat selesai.
            for j in tickets.indices where tickets[j].status == .queued {
                guard let id = tickets[j].currentStageID, workflow.stage(id)?.agent == agent else { continue }
                tickets[j].status = .waitingQuota(stageID: id)
            }
            return []

        case .permissionNeeded(let ticketID, let ask):
            guard let i = ticketIndex(ticketID), case .running = tickets[i].status else { return [] }
            tickets[i].status = switch ask {
            case .command(let text): .needsOwner(.permission(text))
            case .site(let site): .needsOwner(.site(site))
            }
            return []

        case .permissionAnswered(let ticketID):
            guard let i = ticketIndex(ticketID), case .needsOwner(let reason) = tickets[i].status, reason.isPermission else { return [] }
            tickets[i].status = .running(stageID: tickets[i].currentStageID ?? "")
            return []

        case .ticketMerged(let ticketID):
            guard let i = ticketIndex(ticketID), !tickets[i].status.isFinished else { return [] }
            tickets[i].status = .merged
            tickets[i].currentStageID = nil
            var effects = scheduleReadyTickets()
            if allTicketsFinished { effects.append(.runCombinedTests) }
            return effects

        case .ticketConflicted(let ticketID):
            guard let i = ticketIndex(ticketID), !tickets[i].status.isFinished else { return [] }
            guard !tickets[i].hasRetriedConflict, let work = workflow.stages.first(where: { $0.kind == .work }) else {
                tickets[i].status = .needsOwner(.mergeConflict)
                return []
            }
            tickets[i].hasRetriedConflict = true
            return schedule(i, at: work, mode: .resume)

        case .ticketMergeFailed(let ticketID, let detail):
            guard let i = ticketIndex(ticketID), !tickets[i].status.isFinished else { return [] }
            tickets[i].status = .needsOwner(.mergeFailed(detail))
            return []

        case .ticketRetried(let ticketID):
            return again(ticketID, mode: .restart)

        case .ticketContinued(let ticketID):
            return again(ticketID, mode: .resume)

        case .quotaResumed:
            return resumeQuota { _ in true }

        case .gitPrepared(let git):
            self.git = git
            return []

        case .ticketRecorded(let ticketID, let git, let changes, let tests, let suggestions):
            guard let i = ticketIndex(ticketID) else { return [] }
            if let git { tickets[i].git = git }
            if let changes { tickets[i].changes = changes }
            if let tests { tickets[i].tests = tests }
            if let suggestions { tickets[i].suggestions = suggestions }
            return []

        case .ticketCancelled(let ticketID):
            guard let i = ticketIndex(ticketID), !tickets[i].status.isFinished else { return [] }
            tickets[i].status = .cancelled
            for j in tickets.indices where !tickets[j].status.isFinished && tickets[j].dependsOn.contains(ticketID) {
                tickets[j].status = .needsOwner(.dependencyCancelled(ticketID))
            }
            return allTicketsFinished ? [.runCombinedTests] : []

        case .combinedTestsFinished(let result):
            // Ticket yang dilanjutkan selama tes berjalan membuat hasilnya basi; tesnya dijalankan lagi setelah ticket itu selesai.
            guard phase == .active, allTicketsFinished else { return [] }
            combinedTests = result
            guard let tryOut = workflow.stages.first(where: { $0.kind == .tryOut }) else { return finish() }
            // Coba yang dilewati hanya ditutup; Catat tetap dibuka setelah tes gabungan.
            if stageStatus[tryOut.id] == .skipped { return proceed(after: tryOut.id) }
            guard !isFinished(tryOut.id) else { return finish() }
            stageStatus[tryOut.id] = .waitingOwner
            return []

        case .tryOutFeedback(let note):
            guard let tryOut = workflow.stages.first(where: { $0.kind == .tryOut }),
                  stageStatus[tryOut.id] == .waitingOwner else { return [] }
            stageStatus[tryOut.id] = .notStarted
            combinedTests = nil
            tickets.append(Ticket(id: nextTicketID(), title: "Perbaikan dari Coba", body: note))
            return scheduleReadyTickets()

        case .reopened:
            guard folder != nil, phase == .active else { return [] }
            var effects = tickets.filter { $0.isPassed && $0.status == .queued }.map { JobEffect.mergeTicket(ticketID: $0.id) }
            if allTicketsFinished, combinedTests == nil { effects.append(.runCombinedTests) }
            return effects

        case .mergeConfirmed:
            guard phase == .readyToMerge else { return [] }
            phase = .merging
            mergeProblem = nil
            return [.mergeToMain]

        case .mergeFinished:
            guard phase == .merging else { return [] }
            phase = .merged
            return []

        case .mergeStopped(let problem):
            guard phase == .merging else { return [] }
            phase = .readyToMerge
            mergeProblem = problem
            return []

        case .mergeTestsFailed(let tests):
            guard phase == .merging else { return [] }
            phase = .readyToMerge
            combinedTests = tests
            mergeProblem = "\(git?.target ?? "Branch utama") sudah berubah, dan tesnya gagal setelah perubahan itu dibawa masuk."
            return []

        case .mergeConflicted:
            guard phase == .merging else { return [] }
            phase = .active
            combinedTests = nil
            let target = git?.target ?? "branch utama"
            var ticket = Ticket(id: nextTicketID(), title: "Selesaikan bentrok dengan \(target)",
                                body: "Isi \(target) sudah berubah dan bentrok dengan pekerjaan ini. Gabungkan keduanya tanpa menghilangkan maksud salah satunya.",
                                doneWhen: ["Tidak ada tanda bentrok yang tersisa", "Perilaku dari kedua sisi tetap ada"])
            ticket.resolvesTarget = true
            tickets.append(ticket)
            return scheduleReadyTickets()
        }
    }

    public mutating func editWorkflow(_ new: Workflow) throws(WorkflowEditError) {
        let issues = new.validate()
        guard issues.isEmpty else { throw .invalid(issues) }
        for stage in workflow.stages where didStart(stage) {
            guard new.stage(stage.id)?.kind == stage.kind else { throw .changesStartedStage(stage.id) }
        }
        workflow = new
        let ids = Set(new.stages.map(\.id))
        stageStatus = stageStatus.filter { ids.contains($0.key) }
    }
}

// MARK: - Perpindahan tahap

extension Job {
    /// Ticket yang sedang atau akan dikerjakan agent. Setelah Nail ditutup, tidak ada lagi yang mengerjakannya.
    var interruptedTickets: [String] {
        tickets.filter { ticket in
            switch ticket.status {
            case .running: true
            case .queued: ticket.currentStageID != nil
            case .needsOwner(let reason): reason.isPermission
            default: false
            }
        }.map(\.id)
    }

    private var allTicketsFinished: Bool {
        !tickets.isEmpty && tickets.allSatisfy(\.status.isFinished) && tickets.contains { $0.status == .merged }
    }

    private mutating func markForReview(after id: String) {
        guard let index = workflow.stages.firstIndex(where: { $0.id == id }) else { return }
        for stage in workflow.stages[(index + 1)...]
        where isFinished(stage.id) || (stage.kind == .ticketSplit && isPlanSaved) {
            stageStatus[stage.id] = .needsReview
        }
    }

    private func isFinished(_ stageID: String) -> Bool {
        [.done, .skipped, .needsReview].contains(stageStatus[stageID] ?? .notStarted)
    }

    private func ticketIndex(_ id: String) -> Int? {
        tickets.firstIndex { $0.id == id }
    }

    /// Tahap boleh dilewati saat aktif, atau saat belum mulai asal tahap sebelumnya sudah selesai.
    private func canSkip(_ id: String) -> Bool {
        switch stageStatus[id] ?? .notStarted {
        case .running, .waitingOwner, .failed, .waitingQuota:
            return true
        case .notStarted:
            guard let index = workflow.stages.firstIndex(where: { $0.id == id }) else { return false }
            return workflow.stages[..<index].allSatisfy { $0.kind.isPerTicket || isFinished($0.id) }
        default:
            return false
        }
    }

    private func didStart(_ stage: Stage) -> Bool {
        if let status = stageStatus[stage.id], status != .notStarted { return true }
        guard stage.kind.isPerTicket else { return false }
        return tickets.contains {
            $0.reachedStages.contains(stage.id) || $0.currentStageID == stage.id
                || $0.attempts[stage.id] != nil || $0.status == .merged
        }
    }

    private mutating func open(_ stage: Stage) -> [JobEffect] {
        switch stage.kind {
        case .tryOut:
            stageStatus[stage.id] = .waitingOwner
            return []
        case .conversation:
            stageStatus[stage.id] = .waitingOwner
            return [.runStage(stageID: stage.id)]
        default:
            stageStatus[stage.id] = .running
            return [.runStage(stageID: stage.id)]
        }
    }

    private mutating func reopen(_ stage: Stage) -> [JobEffect] {
        stageStatus[stage.id] = stage.kind == .conversation ? .waitingOwner : .running
        return [.runStage(stageID: stage.id)]
    }

    private mutating func complete(_ id: String) -> [JobEffect] {
        stageStatus[id] = .done
        return proceed(after: id)
    }

    /// Membuka tahap berikutnya, atau mulai mengerjakan ticket kalau sudah masuk tahap per ticket.
    private mutating func proceed(after id: String) -> [JobEffect] {
        guard let index = workflow.stages.firstIndex(where: { $0.id == id }) else { return [] }
        for stage in workflow.stages[(index + 1)...] {
            if stage.kind.isPerTicket { return startTickets() }
            if stage.kind == .tryOut { return [] }   // Coba menunggu hasil tes gabungan.
            if isFinished(stage.id) { continue }
            return open(stage)
        }
        return finish()
    }

    private mutating func finish() -> [JobEffect] {
        phase = workflow.stages.contains { $0.kind.isPerTicket } ? .readyToMerge : .completed
        return []
    }

    private mutating func startTickets() -> [JobEffect] {
        if tickets.isEmpty {
            tickets = [Ticket(id: "T01", title: title, body: workflow.stages.compactMap { documents[$0.id] }.last ?? request)]
        }
        return scheduleReadyTickets()
    }

    /// Ticket mulai saat semua ketergantungannya sudah digabung dan tahap Kerjanya belum pernah dijadwalkan.
    /// Ticket yang menunggu digabung punya `currentStageID` kosong juga, jadi riwayat tahapnya yang membedakan.
    private mutating func scheduleReadyTickets() -> [JobEffect] {
        guard let work = workflow.stages.first(where: { $0.kind == .work }) else { return [] }
        var effects: [JobEffect] = []
        for i in tickets.indices
        where tickets[i].status == .queued && tickets[i].currentStageID == nil
            && tickets[i].reachedStages.isEmpty {
            let ready = tickets[i].dependsOn.allSatisfy { id in
                tickets.first { $0.id == id }?.status == .merged
            }
            if ready { effects += schedule(i, at: work) }
        }
        return effects
    }

    /// `force` untuk permintaan pemilik, yang tidak ikut ditahan kuota.
    private mutating func schedule(_ i: Int, at stage: Stage, mode: TurnMode = .start, force: Bool = false) -> [JobEffect] {
        tickets[i].currentStageID = stage.id
        if !tickets[i].reachedStages.contains(stage.id) {
            tickets[i].reachedStages.append(stage.id)
        }
        let isHeld = !force && tickets.indices.contains { $0 != i && quotaAgent(of: tickets[$0]) == stage.agent }
        tickets[i].status = isHeld ? .waitingQuota(stageID: stage.id) : .queued
        return isHeld ? [] : [.runTicketStage(ticketID: tickets[i].id, stageID: stage.id, mode: mode)]
    }

    /// Agent yang kuotanya ditunggu ticket ini.
    private func quotaAgent(of ticket: Ticket) -> AgentID? {
        guard case .waitingQuota(let stageID) = ticket.status else { return nil }
        return workflow.stage(stageID)?.agent
    }

    private mutating func resumeQuota(where matches: (AgentID) -> Bool) -> [JobEffect] {
        var effects: [JobEffect] = []
        for i in tickets.indices {
            guard case .waitingQuota(let id) = tickets[i].status, let stage = workflow.stage(id), matches(stage.agent) else { continue }
            effects += schedule(i, at: stage, mode: .resume, force: true)
        }
        return effects
    }

    private mutating func again(_ ticketID: String, mode: TurnMode) -> [JobEffect] {
        guard let i = ticketIndex(ticketID) else { return [] }
        let before = tickets[i].status
        switch before {
        case .needsOwner, .waitingQuota, .cancelled: break
        default: return []
        }
        // Setelah tes gabungan berjalan, ticket yang dibatalkan tetap dibatalkan.
        if before == .cancelled, combinedTests != nil { return [] }
        tickets[i].attempts = [:]
        tickets[i].hasRetriedConflict = false
        var isWaived = false
        if case .needsOwner(.dependencyCancelled) = before {
            // Pemilik memilih jalan terus tanpa yang dibatalkan.
            let cancelled = Set(tickets.filter { $0.status == .cancelled }.map(\.id))
            tickets[i].dependsOn.removeAll(where: cancelled.contains)
            isWaived = true
        }
        if before == .cancelled || isWaived {
            // Ticket yang dependensinya belum selesai kembali antre, bukan langsung jalan.
            let ready = tickets[i].dependsOn.allSatisfy { id in
                tickets.first { $0.id == id }?.status == .merged
            }
            guard ready else {
                tickets[i].status = .queued
                tickets[i].currentStageID = nil
                tickets[i].reachedStages = []
                return []
            }
        }
        // Yang sudah lulus tidak dikerjakan ulang hanya karena gagal digabung.
        if tickets[i].isPassed { return queueForMerge(i) }
        guard let work = workflow.stages.first(where: { $0.kind == .work }) else { return [] }
        var target = tickets[i].currentStageID.flatMap(workflow.stage) ?? work
        if before == .needsOwner(.tooManyAttempts) { target = previousWorkStage(before: target.id) ?? target }
        // Pemilik menganggap kuotanya sudah ada lagi, jadi ticket lain yang menunggunya ikut dilanjutkan.
        let wasWaiting = quotaAgent(of: tickets[i]) != nil
        let effects = schedule(i, at: target, mode: mode, force: wasWaiting)
        return wasWaiting ? effects + resumeQuota { $0 == target.agent } : effects
    }

    private mutating func queueForMerge(_ i: Int) -> [JobEffect] {
        tickets[i].status = .queued
        tickets[i].currentStageID = nil
        return [.mergeTicket(ticketID: tickets[i].id)]
    }

    private func nextPerTicketStage(after id: String) -> Stage? {
        guard let index = workflow.stages.firstIndex(where: { $0.id == id }) else { return nil }
        return workflow.stages[(index + 1)...].first { $0.kind.isPerTicket }
    }

    private func previousWorkStage(before id: String) -> Stage? {
        guard let index = workflow.stages.firstIndex(where: { $0.id == id }) else { return nil }
        return workflow.stages[..<index].last { $0.kind == .work }
    }

    private func nextTicketID() -> String {
        let highest = tickets.compactMap { Int($0.id.dropFirst()) }.max() ?? 0
        return String(format: "T%02d", highest + 1)
    }
}

public extension AgentID {
    var displayName: String {
        switch self {
        case .claude: "Claude"
        case .codex: "Codex"
        case .hermes: "Hermes"
        case .stitch: "Stitch"
        }
    }
}

extension AgentFailure {
    public func message(agent: AgentID) -> String {
        switch self {
        case .notInstalled: "\(agent.displayName) belum terpasang"
        case .notLoggedIn: "\(agent.displayName) belum login"
        case .quotaExceeded: "Kuota \(agent.displayName) habis"
        case .interrupted: "Agent berhenti sebelum selesai"
        case .sessionLost: "Riwayat percakapan ini sudah tidak ada di \(agent.displayName). Ulangi untuk melanjutkan dari isi chat."
        case .other(let detail): detail
        }
    }
}
