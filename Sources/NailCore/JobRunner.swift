import Foundation
import Observation

public struct ChatMessage: Identifiable, Codable, Sendable {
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
    public let ask: PermissionAsk

    public init(id: UUID, ticketID: String, ask: PermissionAsk) {
        self.id = id
        self.ticketID = ticketID
        self.ask = ask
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
    /// Pertanyaan agent yang belum dijawab, per tahap Percakapan.
    public private(set) var questions: [String: [AgentQuestion]] = [:]
    /// Komentar pemilik pada layar desain, per tahap.
    public private(set) var designComments: [String: [DesignComment]] = [:]
    /// Komentar pemilik pada rencana ticket.
    public private(set) var ticketComments: [TicketComment] = []
    /// Komentar pemilik per bagian dokumen, per tahap.
    public private(set) var documentComments: [String: [DocComment]] = [:]

    /// Dokumen pekerjaan nyata di folder projectnya.
    public private(set) var files = DocumentFiles()
    /// File yang berubah di luar Nail dan menunggu pilihan pemilik.
    public private(set) var conflicts: [FileConflict] = []
    /// Alasan dokumen belum tersimpan di folder project.
    public private(set) var filesError: String?

    private let createdAt: Date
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
        self.createdAt = clock()
    }

    /// Membuka lagi pekerjaan yang tersimpan. Tahap yang belum selesai saat itu menjadi gagal,
    /// karena prosesnya ikut berhenti bersama app.
    public init(saved: SavedJob, adapters: [AgentID: any AgentAdapter], slots: AgentSlots,
                operations: any JobOperations, clock: @escaping () -> Date = { Date() }) {
        var job = saved.job
        for stage in job.workflow.stages where saved.active.contains(stage.id) || job.stageStatus[stage.id] == .running {
            _ = job.apply(.stageFailed(stageID: stage.id, .interrupted))
        }
        job.prepareDesign()
        self.id = job.id
        self.job = job
        self.records = saved.records.map { record in
            guard record.end == nil else { return record }
            var closed = record
            closed.end = max(record.start, saved.savedAt)
            closed.outcome = .failed
            return closed
        }
        self.createdAt = saved.createdAt
        self.adapters = adapters
        self.slots = slots
        self.operations = operations
        self.clock = clock
        chats = saved.chats
        drafts = saved.drafts
        questions = saved.questions
        designComments = saved.designComments
        ticketComments = saved.ticketComments
        documentComments = saved.documentComments
        sessions = saved.sessions
        files = saved.files
    }

    /// Isi yang disimpan ke disk.
    public var saved: SavedJob {
        SavedJob(job: job, createdAt: createdAt, savedAt: clock(), chats: chats, drafts: drafts, questions: questions,
                 designComments: designComments, ticketComments: ticketComments, documentComments: documentComments,
                 sessions: sessions, records: records, files: files, active: thinking)
    }

    /// Menghentikan semua agent, dipakai saat app ditutup.
    public func stopAll() { cancelRuns { _ in true } }

    /// Menyamakan dokumen dengan folder project. File yang diubah dari luar masuk ke `conflicts`.
    public func syncFiles() {
        guard let folder = job.folder else { return }
        var next = files
        var found: [FileConflict] = []
        var problem: String?
        do {
            found = try next.sync(job, in: URL(fileURLWithPath: folder, isDirectory: true))
        } catch AgentFailure.other(let message) {
            problem = message
        } catch {
            problem = error.localizedDescription
        }
        // Hanya yang berubah, supaya pengamatnya tidak dipicu terus.
        if files != next { files = next }
        if conflicts != found { conflicts = found }
        if filesError != problem { filesError = problem }
    }

    /// `useFile` memakai isi file di disk; selain itu file ditimpa versi Nail. File ticket yang
    /// dipertahankan hanya dibiarkan, isinya tidak dibaca kembali.
    public func resolve(_ conflict: FileConflict, useFile: Bool) {
        if !useFile {
            files.overwrite(conflict)
        } else if let stageID = conflict.stageID {
            guard job.stageStatus[stageID] != .running else { return }
            apply(.documentEdited(stageID: stageID, text: conflict.disk))
        } else {
            files.keep(conflict)
        }
        syncFiles()
    }

    /// Tahap berikutnya membaca dokumen dari Nail, jadi file yang berubah harus dipilih dulu.
    private var filesAreSettled: Bool {
        syncFiles()
        return conflicts.isEmpty
    }

    /// Teks aktivitas tanpa pertanyaan, per ticket atau tahap.
    public var activity: [String: [String]] {
        log.compactMapValues { entries in
            let lines = entries.filter { !$0.isQuestion }.map(\.text)
            return lines.isEmpty ? nil : lines
        }
    }

    public func send(_ event: JobEvent) {
        switch event {
        case .approved, .conversationAccepted, .skipped, .stageRerun:
            guard filesAreSettled else { return }
        default: break
        }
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

        case .ticketCancelled(let ticketID), .ticketRetried(let ticketID), .ticketContinued(let ticketID):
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

    /// Komentar hanya diterima selama desainnya menunggu pemilik.
    @discardableResult
    public func comment(on element: (path: String, label: String), screenID: String, text: String,
                        stageID: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, job.stageStatus[stageID] == .waitingOwner,
              job.designs[stageID]?.contains(where: { $0.id == screenID }) == true else { return false }
        designComments[stageID, default: []].append(DesignComment(
            screenID: screenID, path: element.path, label: element.label, text: trimmed))
        return true
    }

    /// Permintaan untuk semua layar, langsung dikirim bersama komentar lain yang belum dikirim.
    public func requestRestyle(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, job.canRestyle else { return }
        // Yang gagal terkirim tetap terbuka, jadi menekan lagi tidak menggandakannya.
        if !openComments(Stage.designID).contains(where: { $0.screenID == DesignComment.everyScreen && $0.text == trimmed }) {
            designComments[Stage.designID, default: []].append(DesignComment(
                screenID: DesignComment.everyScreen, path: "", label: "Semua layar", text: trimmed))
        }
        requestRevision(stageID: Stage.designID)
    }

    /// Meminta agent memindahkan nilai desain lama ke variabel, supaya temanya bisa diganti.
    public func prepareTheme() { requestRestyle(Self.themeRequest) }

    static let themeRequest = "Siapkan tema: pindahkan warna, huruf, dan sudut ke variabel tema yang ditentukan. Tampilan, susunan, dan teksnya tetap sama persis."

    /// Mengganti tema semua layar tanpa agent.
    public func setTheme(_ theme: DesignTheme) {
        guard filesAreSettled else { return }
        apply(.themeChanged(theme))
    }

    public func removeComment(_ id: UUID, stageID: String) {
        guard job.stageStatus[stageID] == .waitingOwner else { return }
        designComments[stageID]?.removeAll { $0.id == id && !$0.resolved }
    }

    /// Komentar hanya diterima selama rencananya menunggu pemilik.
    @discardableResult
    public func comment(onTicket ticket: Ticket, text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, planIsWaiting, job.tickets.contains(where: { $0.id == ticket.id }) else { return false }
        ticketComments.append(TicketComment(ticketID: ticket.id, title: ticket.title, text: trimmed))
        return true
    }

    public func removeTicketComment(_ id: UUID) {
        guard planIsWaiting else { return }
        ticketComments.removeAll { $0.id == id && !$0.resolved }
    }

    /// Komentar pada satu bagian dokumen; bagian kosong berarti seluruh dokumen.
    @discardableResult
    public func comment(onSection section: String, text: String, stageID: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, job.stage(stageID)?.kind == .document, job.documents[stageID] != nil,
              job.stageStatus[stageID] == .waitingOwner else { return false }
        documentComments[stageID, default: []].append(DocComment(section: section, text: trimmed))
        return true
    }

    public func removeDocumentComment(_ id: UUID, stageID: String) {
        guard job.stageStatus[stageID] == .waitingOwner else { return }
        documentComments[stageID]?.removeAll { $0.id == id && !$0.resolved }
    }

    private var planIsWaiting: Bool {
        job.workflow.stages.contains { $0.kind == .ticketSplit && job.stageStatus[$0.id] == .waitingOwner }
    }

    /// Komentar di tahap ini yang belum dikirim ke agent.
    public func unsentComments(stageID: String) -> Int {
        openComments(stageID).count + openTicketComments(stageID).count + openDocumentComments(stageID).count
    }

    /// Mengirim semua komentar terbuka sekaligus. Komentarnya baru dianggap selesai setelah
    /// desain barunya datang, jadi revisi yang gagal tidak menghilangkannya.
    public func requestRevision(stageID: String) {
        guard job.stageStatus[stageID] == .waitingOwner || (stageID == Stage.designID && job.canRestyle),
              unsentComments(stageID: stageID) > 0, filesAreSettled else { return }
        apply(.revisionRequested(stageID: stageID))
        startRun(stageID: stageID, ticketID: nil, message: nil)
    }

    private func openComments(_ stageID: String) -> [DesignComment] {
        (designComments[stageID] ?? []).filter { !$0.resolved }
    }

    private func openDocumentComments(_ stageID: String) -> [DocComment] {
        (documentComments[stageID] ?? []).filter { !$0.resolved }
    }

    private func openTicketComments(_ stageID: String) -> [TicketComment] {
        job.stage(stageID)?.kind == .ticketSplit ? ticketComments.filter { !$0.resolved } : []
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

    func seedChats(_ value: [String: [ChatMessage]], drafts: [String: String] = [:],
                   questions: [String: [AgentQuestion]] = [:]) {
        chats = value
        self.questions = questions
        self.drafts.merge(drafts) { _, new in new }
    }

    // MARK: - Menjalankan effect

    private func apply(_ event: JobEvent) {
        dispatch(job.apply(event))
    }

    private func resolveDocumentComments(_ request: AgentRequest) {
        let sent = Set(request.documentComments.map(\.id))
        for index in (documentComments[request.stage.id] ?? []).indices
        where sent.contains(documentComments[request.stage.id]![index].id) {
            documentComments[request.stage.id]![index].resolved = true
        }
    }

    private func dispatch(_ effects: [JobEffect]) {
        syncFiles()
        for effect in effects {
            switch effect {
            case .runStage(let stageID):
                startRun(stageID: stageID, ticketID: nil, message: nil)
            case .runTicketStage(let ticketID, let stageID, _):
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
                startSide { runner in
                    await runner.operations.mergeToMain(job: runner.job)
                    runner.apply(.mergeFinished)
                }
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
        if talks { questions[stageID] = nil }
        // Dibaca di sini, supaya tahap yang diulang setelah gagal tetap mengerjakan revisinya.
        let comments = ticketID == nil ? openComments(stageID) : []
        let onTickets = ticketID == nil ? openTicketComments(stageID) : []
        let onSections = ticketID == nil ? openDocumentComments(stageID) : []
        let revision = revisionMessage(for: comments, screens: job.designs[stageID] ?? [])
            ?? revisionMessage(for: onSections)
            ?? revisionMessage(for: onTickets.map { DocComment(section: "\($0.ticketID) \($0.title)", text: $0.text) },
                               subject: "rencana ticket")
        // Tahap yang diulang setelah gagal menjawab pesan pemilik yang belum terjawab.
        let unanswered = talks ? chats[stageID]?.last.flatMap { $0.fromOwner ? $0.text : nil } : nil
        var documents = job.documents
        // Tema ditambahkan Nail di atas desainnya, jadi agent merevisi nilai aslinya.
        if stageID == Stage.designID { documents[stageID] = documents[stageID].map(DesignTheme.withoutSection) }
        let request = AgentRequest(
            jobID: job.id, stage: stage, ticket: ticket, request: job.briefing,
            documents: documents, designs: job.designs,
            sessionID: talks ? sessions[stageID] : nil,
            message: (talks ? transcript(stageID) : nil) ?? message ?? revision ?? unanswered, comments: comments,
            plan: onTickets.isEmpty ? [] : job.tickets, ticketComments: onTickets,
            documentComments: onSections)
        let target: RunTarget = ticketID.map { .ticket(ticketID: $0, stageID: stageID) } ?? .stage(stageID: stageID)
        spawn(request, adapter: adapter, target: target)
    }

    /// Isi chat untuk sesi baru, kalau sesi yang lama hilang.
    private func transcript(_ stageID: String) -> String? {
        guard job.folder != nil, sessions[stageID] == nil, let chat = chats[stageID],
              chat.contains(where: { !$0.fromOwner }) else { return nil }
        var parts = ["Lanjutkan percakapan ini."] + chat.map { "\($0.fromOwner ? "Pemilik" : "Agent"): \($0.text)" }
        if let draft = drafts[stageID] { parts.append("Draf terakhir:\n\(draft)") }
        return parts.joined(separator: "\n\n")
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
        case .process:
            return false
        case .permission(let id, let ask):
            guard let ticket = request.ticket else { return false }
            permissions.append(PendingPermission(id: id, ticketID: ticket.id, ask: ask))
            permissionAgents[id] = request.stage.agent
            permissionRuns[id] = request.runID
            openWaits[request.runID] = clock()
            log[ticket.id, default: []].append(ActivityEntry(
                runID: request.runID, at: clock(), text: ask.text, isQuestion: true))
            apply(.permissionNeeded(ticketID: ticket.id, ask))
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
        if case .verdict(false, _, _, _) = result {
            close(request.runID, .checkFailed)
        } else {
            close(request.runID, .succeeded)
        }
        switch result {
        case .conversation(let reply, let draft, let asked):
            chats[request.stage.id, default: []].append(ChatMessage(fromOwner: false, text: reply))
            drafts[request.stage.id] = draft
            let clean = AgentQuestion.cleaned(asked)
            questions[request.stage.id] = clean.isEmpty ? nil : clean
        case .document(let text):
            resolveDocumentComments(request)
            apply(.documentReady(stageID: request.stage.id, text: text))
        case .design(let text, let screens):
            resolveDocumentComments(request)
            let sent = Set(request.comments.map(\.id))
            for index in (designComments[request.stage.id] ?? []).indices
            where sent.contains(designComments[request.stage.id]![index].id) {
                designComments[request.stage.id]![index].resolved = true
            }
            apply(.designReady(stageID: request.stage.id, text: text, screens: screens))
        case .tickets(let tickets, let points):
            let sent = Set(request.ticketComments.map(\.id))
            for index in ticketComments.indices where sent.contains(ticketComments[index].id) {
                ticketComments[index].resolved = true
            }
            apply(.ticketsProposed(tickets, specPoints: points))
        case .work(let files):
            if !files.isEmpty {
                addActivity(files.count == 1 ? "Mengubah 1 file" : "Mengubah \(files.count) file",
                            request: request)
            }
            guard let ticket = request.ticket else { return }
            apply(.workFinished(ticketID: ticket.id, stageID: request.stage.id))
        case .verdict(let passed, let report, let findings, let suggestions):
            if !report.isEmpty { addActivity(report, request: request) }
            guard let ticket = request.ticket else { return }
            if !suggestions.isEmpty { apply(.ticketRecorded(ticketID: ticket.id, suggestions: suggestions)) }
            apply(.checkFinished(ticketID: ticket.id, stageID: request.stage.id,
                                 passed: passed, findings: findings))
        }
    }

    private func failed(_ request: AgentRequest, _ failure: AgentFailure) {
        close(request.runID, .failed)
        if failure == .sessionLost { sessions[request.stage.id] = nil }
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
