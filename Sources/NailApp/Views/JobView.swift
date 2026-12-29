import NailCore
import SwiftUI

/// Layar pekerjaan: header, pipeline rail, decision bar, and a body that follows the
/// active stage: conversation, ticket plan, ticket detail, try-out, or the overview.
///
/// Everything shown is read from `JobRunner` and `Job`; buttons send events through
/// `AppModel`, so no engine state is copied into view text.
struct JobView: View {
    let model: AppModel
    let runner: JobRunner
    /// Closed at first: the crew needs the width.
    @State var documentsOpen = false
    @State private var showsWorkflowEditor = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var job: Job { runner.job }

    private enum Mode: Equatable {
        case overview
        case conversation(String)
        case document(String)
        case plan(String)
        case tryOut(String)
        case ticket(String)
        /// Tahap selesai yang dibuka lagi dari rel, hanya untuk dibaca.
        case finished(String)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            header
            PipelineView(items: pipeline(for: job), stages: job.workflow.stages, openedID: openedStageID,
                         onOpen: { model.toggleStage($0, jobID: job.id) },
                         onClose: { model.showJob(job.id) })
                // Pekerjaan lain berarti rel lain: tanpa ini T01 tampak berpindah tahap
                // saat pemilik hanya memilih pekerjaan lain di sidebar.
                .id(job.id)
            decisionBar
            if showsFiles { FileConflictCard(runner: runner) }
            // The body scrolls like the design page, so a 12-stage workflow with 20
            // tickets is not silently clipped in a short window.
            ShadowScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    // Ikut di-scroll: isiannya bisa lebih tinggi daripada jendela.
                    if let setup { ProjectSetupCard(model: model, runner: runner, readiness: setup).id(job.id) }
                    content
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                        .fadesIn(on: mode)
                }
            }
            .frame(maxHeight: .infinity)
            if case .conversation(let id) = mode, let stage = job.stage(id) {
                ConversationComposer(model: model, runner: runner, stage: stage).id([job.id.uuidString, id])
            }
        }
        .overlay(alignment: .trailing) { chatDrawer }
        .animation(Theme.ease(reduceMotion), value: model.showsChat)
        .onChange(of: [job.id.uuidString, chatStage?.id ?? ""]) { model.showsChat = false }
        .padding(.top, 24)
        .padding(.leading, 20)
        .padding(.trailing, 32)
        .padding(.bottom, 32)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        // Kekurangannya terlihat bersama rencananya, bukan baru setelah Mulai ditekan.
        .task(id: [job.id.uuidString, job.folder ?? "", "\(job.isPlanSaved)"]) {
            if job.isPlanSaved { await model.refreshSetup(of: runner) }
        }
        .sheet(isPresented: $showsWorkflowEditor) {
            JobWorkflowEditor(runner: runner) { showsWorkflowEditor = false }
        }
    }

    /// Tahap percakapan yang sedang tampil, juga yang sudah selesai.
    private var chatStage: Stage? {
        switch mode {
        case .conversation(let id), .finished(let id): job.stage(id).flatMap { $0.kind == .conversation ? $0 : nil }
        default: nil
        }
    }

    @ViewBuilder
    private var chatDrawer: some View {
        if model.showsChat, let stage = chatStage {
            ZStack(alignment: .trailing) {
                // Klik di luar panel menutupnya.
                Color.clear.contentShape(Rectangle()).onTapGesture { model.showsChat = false }
                    .accessibilityHidden(true)
                ChatDrawer(messages: runner.chats[stage.id] ?? [], agent: job.stage(stage.id)?.agent ?? stage.agent,
                           emptyText: openedStageID == nil ? "Belum ada pesan." : "Percakapan tahap ini tidak tersimpan.",
                           isOpen: Binding { model.showsChat } set: { model.showsChat = $0 })
                    // Kotak pesan di bawah tetap bisa dipakai selama percakapannya dibaca.
                    .padding(.bottom, openedStageID == nil ? 78 : 0)
            }
            .transition(.move(edge: .trailing).combined(with: .offset(x: 40)))
        }
    }

    private var showsFiles: Bool {
        if case .ticket = mode { return false }
        return !runner.conflicts.isEmpty || runner.filesError != nil
    }

    /// Kartu persiapan hanya di layar pekerjaan. Peringatan hanya berguna sebelum ticket dimulai.
    private var setup: Readiness? {
        switch mode {
        case .ticket, .finished: return nil
        default: break
        }
        guard runner.conflicts.isEmpty, let readiness = model.setups[job.id] else { return nil }
        return readiness.isReady && job.git != nil ? nil : readiness
    }

    // MARK: - Which screen

    /// The selected screen follows the job's active stage; a selected ticket wins.
    private var mode: Mode {
        if let id = model.selectedTicketID, runner.liveTicket(id) != nil {
            return .ticket(id)
        }
        if let openedStageID { return .finished(openedStageID) }
        guard let stage = job.activeStage else { return .overview }
        switch stage.kind {
        case .conversation:
            return .conversation(stage.id)
        // Dokumen dan desain tetap terlihat selama direvisi, juga kalau revisinya gagal.
        case .document where job.stageStatus[stage.id] == .waitingOwner || job.documents[stage.id] != nil:
            return .document(stage.id)
        // Begitu juga rencana ticket.
        case .ticketSplit where !job.tickets.isEmpty:
            return .plan(stage.id)
        case .tryOut:
            return .tryOut(stage.id)
        default:
            return .overview
        }
    }

    /// Tahap yang diulang selagi dibaca tidak lagi selesai, jadi layarnya kembali ke pekerjaan.
    private var openedStageID: String? {
        guard let id = model.openedStageID,
              pipeline(for: job).contains(where: { $0.id == id && $0.canReopen }) else { return nil }
        return id
    }

    // MARK: - Header

    @ViewBuilder
    private var header: some View {
        if case .ticket(let id) = mode, let ticket = runner.liveTicket(id) {
            ticketHeader(ticket)
        } else {
            jobHeader
        }
    }

    private func ticketHeader(_ ticket: Ticket) -> some View {
        HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(ticket.id) \(ticket.title)")
                    .font(.system(size: 28, weight: .bold))
                    .tracking(-0.03)
                    .lineLimit(2)
                Text("Bagian dari \(job.title), dikerjakan \(job.agent(forTicket: ticket.id)?.name ?? "agent")")
                    .font(.nail(14))
                    .foregroundStyle(Theme.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 16)
            HStack(spacing: 14) {
                Badge(ticket.statusLabel(in: job.workflow), tone: ticket.tone, symbol: ticket.symbol)
                KitButton("Kembali ke pekerjaan", symbol: "chevron.left") {
                    model.showJob(job.id)
                }
                .help("Kembali ke daftar ticket pekerjaan ini")
                .keyboardShortcut(.escape, modifiers: [])
            }
        }
    }

    private var jobHeader: some View {
        HStack(spacing: 16) {
            Tetes(mood(of: runner), size: 72).id(job.id)
            VStack(alignment: .leading, spacing: 2) {
                Text(job.title)
                    .font(.system(size: 28, weight: .bold))
                    .tracking(-0.03)
                    .lineLimit(2)
                Text(subtitle)
                    .font(.nail(14))
                    .foregroundStyle(Theme.secondary)
                    .lineLimit(2)
            }
            Spacer(minLength: 16)
            HStack(spacing: 14) {
                if case .finished = mode {
                    KitButton("Kembali ke pekerjaan", symbol: "chevron.left") {
                        model.showJob(job.id)
                    }
                    .help("Kembali ke tahap yang sedang berjalan")
                    // Escape menutup percakapan dulu.
                    .keyboardShortcut(model.showsChat ? nil : KeyboardShortcut(.escape, modifiers: []))
                }
                if job.folder != nil, model.hasProfile(runner) {
                    IconButton(systemImage: "wrench.and.screwdriver", help: "Ubah Siapkan project") { model.editProfile(of: runner) }
                }
                if mode == .overview {
                    KitButton("Ubah alur", symbol: "arrow.triangle.branch") {
                        showsWorkflowEditor = true
                    }
                    .help("Ubah salinan alur untuk pekerjaan ini")
                    IconButton(systemImage: "slider.horizontal.3",
                               help: documentsOpen ? "Tutup panel Dokumen" : "Buka panel Dokumen") {
                        withAnimation(Theme.ease(reduceMotion)) { documentsOpen.toggle() }
                    }
                }
            }
        }
    }

    private var subtitle: String {
        switch mode {
        case .conversation(let id):
            return "Tahap \(job.stage(id)?.name ?? id): agent menulis draf dari jawaban Anda."
        case .document(let id):
            let name = job.stage(id)?.name ?? id
            if job.stageStatus[id] == .running { return "Tahap \(name): agent sedang merevisi." }
            guard job.stageStatus[id] == .waitingOwner else { return "Tahap \(name) belum selesai." }
            return "Tahap \(name): \(job.designs[id] == nil ? "dokumen" : "desain") menunggu persetujuan Anda."
        case .finished(let id):
            let ending = id == Stage.designID && job.canRestyle ? "Temanya masih bisa diubah." : "Layar ini hanya untuk dibaca."
            return "Tahap \(job.stage(id)?.name ?? id) sudah selesai. \(ending)"
        case .plan(let id) where job.stageStatus[id] == .running:
            return "\(agent(of: id).name) sedang merevisi rencana ticket."
        case .plan where job.isPlanSaved:
            return "Alur \(job.workflow.name). Komentari ticketnya untuk minta revisi, atau mulai kerjakan."
        case .plan(let id) where job.stageStatus[id] != .waitingOwner:
            return "Tahap \(job.stage(id)?.name ?? id) belum selesai."
        case .plan(let id):
            return "Rencana ticket dari \(agent(of: id).name), menunggu persetujuan Anda."
        case .tryOut:
            return "Alur \(job.workflow.name), giliran Anda mencoba hasilnya."
        default:
            let running = job.tickets.filter { if case .running = $0.status { true } else { false } }.count
            let waiting = job.tickets.filter { if case .needsOwner = $0.status { true } else { false } }.count
            if job.folder != nil, job.phase == .active, job.combinedTests == nil, job.tickets.contains(where: { $0.status == .merged }),
               job.tickets.allSatisfy(\.status.isFinished) {
                return "Semua ticket selesai. Tes gabungan sedang berjalan."
            }
            var parts = ["Alur \(job.workflow.name)"]
            if running > 0 { parts.append("\(running) ticket berjalan") }
            if waiting > 0 { parts.append("\(waiting) menunggu Anda") }
            return parts.joined(separator: ", ")
        }
    }

    private func agent(of stageID: String) -> AgentID {
        job.stage(stageID)?.agent ?? .claude
    }

    // MARK: - Decisions

    /// Decision buttons live in one place, under the rail. The try-out screen has its
    /// own "Puas" action like the design; the ticket screen has its own ticket actions.
    @ViewBuilder
    private var decisionBar: some View {
        switch mode {
        case .ticket, .tryOut, .finished:
            EmptyView()
        default:
            if !job.hasStarted {
                notStartedRow
            } else if !runner.conflicts.isEmpty {
                // File yang berubah harus dipilih dulu; kartunya ada di bawah rel.
                EmptyView()
            } else if job.phase == .readyToMerge || job.phase == .merging {
                MergeCard(model: model, runner: runner).id(job.id)
            } else if job.isPlanSaved {
                planRow
            } else if job.quotaTickets > 0 {
                quotaRow
            } else if let decision = runner.ownerDecision {
                decisionRow(decision)
            } else if let prompt = job.stagePrompt {
                promptRow(prompt)
            }
        }
    }

    private var notStartedRow: some View {
        let time = model.scheduledTime(jobID: job.id)
        return HStack(spacing: 16) {
            Text(time.map { "Dimulai otomatis \(Clock.dayAndTime($0))." } ?? "Pekerjaan ini belum dimulai.")
                .font(.nail(14))
                .foregroundStyle(Theme.secondary)
            Spacer(minLength: 16)
            KitButton(time == nil ? "Jadwalkan" : "Ubah jadwal", symbol: "calendar") {
                model.schedulePicks = [AppModel.scheduleKey(job.id, nil)]
                model.select(.schedule)
            }
            KitButton("Mulai sekarang", role: .primary, symbol: "play.fill") {
                model.start(runner)
                model.runDueSchedules()
            }
            .disabled(model.starting.contains(job.id))
        }
        .accessibilityElement(children: .contain)
    }

    /// Rencana ticket di project nyata: tombolnya langsung menyalakan agent.
    private var planRow: some View {
        let decision = runner.ownerDecision, isStarting = model.starting.contains(job.id)
        let canStart = decision.map(runner.canRun) ?? false
        return HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text(planNote).font(.nail(14))
                if let folder = runner.files.folder {
                    Text(folder).font(.nail(12)).textSelection(.enabled)
                }
            }
            .foregroundStyle(Theme.secondary)
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 16)
            if runner.files.folder != nil {
                KitButton("Buka folder", symbol: "folder") { model.revealDocuments(of: runner) }
                    .help("Buka dokumen pekerjaan ini di Finder")
            }
            KitButton(isStarting ? "Memeriksa…" : "Setujui dan mulai", role: setup?.isReady == false ? .secondary : .primary, symbol: isStarting ? nil : "play.fill") {
                if let decision { model.decide(decision, on: runner) }
            }
            .disabled(!canStart || isStarting)
            .help(canStart ? "Setujui rencana dan mulai mengerjakan ticketnya" : planNote)
        }
        .accessibilityElement(children: .contain)
    }

    private var planNote: String {
        guard let decision = runner.ownerDecision else { return "Rencana ticket menunggu persetujuan Anda." }
        // Alasan tidak bisa disetujui dan komentar yang belum dikirim lebih penting daripada jumlahnya.
        if !runner.canRun(decision) || runner.ticketComments.contains(where: { !$0.resolved }) { return runner.caption(for: decision) }
        return "\(job.tickets.count) ticket, paling banyak \(model.settings.agentLimit) agent bersamaan. Memakai kuota langganan Claude Anda."
    }

    private var quotaRow: some View {
        HStack(spacing: 16) {
            Text("Kuota Claude habis. \(job.quotaTickets) ticket menunggu.")
                .font(.nail(14)).foregroundStyle(Theme.secondary)
            Spacer(minLength: 16)
            KitButton("Jadwalkan", symbol: "calendar") {
                let whole = AppModel.scheduleKey(job.id, nil)
                model.schedulePicks = Set(model.schedulables.filter { $0.jobID == job.id }.map(\.id).sorted().prefix(1))
                if model.schedulables.contains(where: { $0.id == whole }) { model.schedulePicks = [whole] }
                model.select(.schedule)
            }
            KitButton("Lanjutkan semua", role: .primary, symbol: "play.fill") { model.resumeQuota(on: runner) }
        }
        .accessibilityElement(children: .contain)
    }

    private func decisionRow(_ decision: JobDecision) -> some View {
        let optional = runner.optionalStageAwaiting.flatMap { $0.id == decision.stageID ? $0 : nil }
        return HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text(runner.caption(for: decision))
                    .font(.nail(14))
                    .foregroundStyle(Theme.secondary)
                if let optional {
                    Text(skipHint(optional))
                        .font(.nail(12))
                        .foregroundStyle(Theme.secondary)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 16)
            if let optional {
                KitButton("Lewati", symbol: "forward") {
                    model.skip(optional.id, on: runner)
                }
                .help(skipHint(optional))
                .accessibilityLabel("Lewati \(optional.name). \(skipHint(optional))")
            }
            KitButton(decision.button, role: .primary) {
                model.decide(decision, on: runner)
            }
            .disabled(!runner.canRun(decision))
            .help(runner.canRun(decision) ? decision.button : runner.caption(for: decision))
            .accessibilityLabel("\(decision.button). \(runner.caption(for: decision))")
        }
        .accessibilityElement(children: .contain)
    }

    private func promptRow(_ prompt: StagePrompt) -> some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text(prompt.reason)
                    .font(.nail(14))
                    .foregroundStyle(Theme.secondary)
                if let hint = prompt.skipHint {
                    Text(hint)
                        .font(.nail(12))
                        .foregroundStyle(Theme.secondary)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 16)
            if prompt.canSkip {
                KitButton("Lewati", symbol: "forward") {
                    model.skip(prompt.stageID, on: runner)
                }
                .help(prompt.skipHint ?? "Lewati \(prompt.name)")
                .accessibilityLabel("Lewati \(prompt.name). \(prompt.skipHint ?? "")")
            }
            if prompt.canConfirm {
                KitButton("Sudah sesuai", role: .primary, symbol: "checkmark") {
                    model.confirmReview(prompt.stageID, on: runner)
                }
                .help("Tandai \(prompt.name) sudah sesuai")
            }
            if prompt.canRerun {
                KitButton("Ulangi", role: prompt.canConfirm ? .secondary : .primary,
                          symbol: "arrow.clockwise") {
                    model.rerun(prompt.stageID, on: runner)
                }
                .help("Ulangi \(prompt.name)")
            }
        }
        .accessibilityElement(children: .contain)
    }

    private func skipHint(_ stage: Stage) -> String {
        "Kalau dilewati, \(stage.name) tidak dijalankan dan tahap berikutnya langsung dibuka."
    }

    // MARK: - Content

    @ViewBuilder
    private var content: some View {
        switch mode {
        case .ticket(let id):
            if let ticket = runner.liveTicket(id) {
                TicketDetailView(model: model, runner: runner, ticket: ticket)
            }
        case .conversation(let id):
            if let stage = job.stage(id) {
                ConversationView(model: model, runner: runner, stage: stage)
                    .id([job.id.uuidString, id])
            }
        case .document(let id):
            if let stage = job.stage(id) {
                if job.designs[id] != nil {
                    DesignCanvasView(model: model, runner: runner, stage: stage)
                        .id(job.id)
                } else {
                    StageDocumentView(model: model, runner: runner, stage: stage)
                        .id(job.id)
                }
            }
        case .plan(let id):
            if let stage = job.stage(id) {
                TicketPlanView(model: model, runner: runner, stage: stage)
                    .id(job.id)
            }
        case .tryOut(let id):
            if let stage = job.stage(id) {
                TryOutView(model: model, runner: runner, stage: stage)
            }
        case .finished(let id):
            if let stage = job.stage(id) {
                FinishedStageView(model: model, runner: runner, stage: stage)
                    .id(id)
            }
        case .overview:
            overview
        }
    }

    private var overview: some View {
        HStack(alignment: .top, spacing: 28) {
            VStack(alignment: .leading, spacing: 26) {
                ForEach(runner.permissions) { permission in
                    PermissionBanner(permission, in: job) { choice in
                        model.answer(permission, on: runner, choice.decision)
                    }
                }
                ticketList
            }
            // Kartu izin menggeser daftar ticket dengan halus saat muncul dan dijawab.
            .animation(Theme.ease(reduceMotion), value: runner.permissions.map(\.id))
            .frame(maxWidth: .infinity, alignment: .topLeading)
            if documentsOpen {
                DocumentPanel(job: job, preferred: preferredDocument)
            }
        }
    }

    // MARK: - Kru

    @ViewBuilder
    private var ticketList: some View {
        if let stage = job.activeStage, job.stageStatus[stage.id] == .running {
            workingCard(stage)
        } else if job.tickets.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("Ticket").font(.nail(16, .bold))
                Text(job.hasStarted ? "Ticket muncul setelah tahap Ticket disetujui." : "Ticket muncul setelah pekerjaan dimulai.")
                    .font(.nail(13))
                    .foregroundStyle(Theme.secondary)
                    .padding(.vertical, 8)
            }
            .kitCard(padding: 22, radius: Theme.sectionRadius)
        } else {
            CrewView(job: job, activity: runner.activity,
                     open: { model.select(.ticket(job: job.id, id: $0)) },
                     retry: { model.resume($0, on: runner) })
                // Pekerjaan lain berarti kru lain, jadi tetes yang masih di jalan tidak ikut.
                .id(job.id)
        }
    }

    /// Dokumen dari agent asli bisa makan beberapa menit, jadi yang sedang dibacanya ditampilkan.
    private func workingCard(_ stage: Stage) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            ThinkingLoader(phase: "\(stage.agent.name) mengerjakan \(stage.name)")
            ForEach(Array((runner.activity[stage.id] ?? []).suffix(4).enumerated()), id: \.offset) { _, line in
                Text(line).font(.nail(13)).foregroundStyle(Theme.secondary).lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .kitCard(padding: 22, radius: Theme.sectionRadius)
    }

    /// Saat satu dokumen menunggu persetujuan, panel memilih dokumen itu, bukan yang pertama.
    private var preferredDocument: String? {
        guard let stage = job.activeStage, stage.kind == .document,
              job.stageStatus[stage.id] == .waitingOwner else { return nil }
        return stage.id
    }
}
