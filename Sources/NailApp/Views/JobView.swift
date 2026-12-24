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
    /// Window width, used to decide whether the document panel is an inspector.
    let windowWidth: CGFloat

    /// Below this width the document panel can be opened and closed.
    private static let inspectorWidth: CGFloat = 1200

    @State private var openDocuments: Bool?
    @State private var showsWorkflowEditor = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var job: Job { runner.job }
    private var documentsOpen: Bool { openDocuments ?? (windowWidth >= Self.inspectorWidth) }

    private enum Mode: Equatable {
        case overview
        case conversation(String)
        case document(String)
        case plan(String)
        case tryOut(String)
        case ticket(String)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            header
            PipelineView(items: pipeline(for: job), stages: job.workflow.stages)
                // Pekerjaan lain berarti rel lain: tanpa ini T01 tampak berpindah tahap
                // saat pemilik hanya memilih pekerjaan lain di sidebar.
                .id(job.id)
            decisionBar
            // The body scrolls like the design page, so a 12-stage workflow with 20
            // tickets is not silently clipped in a short window.
            ShadowScrollView {
                content
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                    .fadesIn(on: mode)
            }
            .frame(maxHeight: .infinity)
        }
        .padding(.top, 24)
        .padding(.leading, 20)
        .padding(.trailing, 32)
        .padding(.bottom, 32)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .sheet(isPresented: $showsWorkflowEditor) {
            JobWorkflowEditor(runner: runner) { showsWorkflowEditor = false }
        }
    }

    // MARK: - Which screen

    /// The selected screen follows the job's active stage; a selected ticket wins.
    private var mode: Mode {
        if let id = model.selectedTicketID, runner.liveTicket(id) != nil {
            return .ticket(id)
        }
        guard let stage = job.activeStage else { return .overview }
        switch stage.kind {
        case .conversation:
            return .conversation(stage.id)
        case .document where job.stageStatus[stage.id] == .waitingOwner:
            return .document(stage.id)
        case .ticketSplit where job.stageStatus[stage.id] == .waitingOwner:
            return .plan(stage.id)
        case .tryOut:
            return .tryOut(stage.id)
        default:
            return .overview
        }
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
                Badge(ticket.statusLabel(in: job.workflow), tone: ticketTone(ticket), symbol: ticketSymbol(ticket))
                KitButton("Kembali ke pekerjaan", symbol: "chevron.left") {
                    model.showJob(job.id)
                }
                .help("Kembali ke daftar ticket pekerjaan ini")
                .keyboardShortcut(.escape, modifiers: [])
            }
        }
    }

    private var jobHeader: some View {
        HStack(alignment: .top, spacing: 16) {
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
                if mode == .overview {
                    KitButton("Ubah alur", symbol: "arrow.triangle.branch") {
                        showsWorkflowEditor = true
                    }
                    .help("Ubah salinan alur untuk pekerjaan ini")
                    IconButton(systemImage: "slider.horizontal.3",
                               help: documentsOpen ? "Tutup panel Dokumen" : "Buka panel Dokumen") {
                        withAnimation(Theme.ease(reduceMotion)) { openDocuments = !documentsOpen }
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
            return "Tahap \(job.stage(id)?.name ?? id): dokumen menunggu persetujuan Anda."
        case .plan:
            return "Rencana ticket dari \(workAgent.name), menunggu persetujuan Anda."
        case .tryOut:
            return "Alur \(job.workflow.name), giliran Anda mencoba hasilnya."
        default:
            let running = job.tickets.filter { if case .running = $0.status { true } else { false } }.count
            let waiting = job.tickets.filter { if case .needsOwner = $0.status { true } else { false } }.count
            var parts = ["Alur \(job.workflow.name)"]
            if running > 0 { parts.append("\(running) ticket berjalan") }
            if waiting > 0 { parts.append("\(waiting) menunggu Anda") }
            return parts.joined(separator: ", ")
        }
    }

    private var workAgent: AgentID {
        job.workflow.stages.first { $0.kind == .work }?.agent ?? .claude
    }

    // MARK: - Decisions

    /// Decision buttons live in one place, under the rail. The try-out screen has its
    /// own "Puas" action like the design; the ticket screen has its own ticket actions.
    @ViewBuilder
    private var decisionBar: some View {
        switch mode {
        case .ticket, .tryOut:
            EmptyView()
        default:
            if !job.hasStarted {
                notStartedRow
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
                runner.send(.start)
                model.runDueSchedules()
            }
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
            }
        case .document(let id):
            if let stage = job.stage(id) {
                DocumentApprovalView(job: job, stage: stage)
            }
        case .plan:
            TicketPlanView(job: job)
        case .tryOut(let id):
            if let stage = job.stage(id) {
                TryOutView(model: model, runner: runner, stage: stage)
            }
        case .overview:
            overview
        }
    }

    private var overview: some View {
        HStack(alignment: .top, spacing: 28) {
            VStack(alignment: .leading, spacing: 26) {
                ForEach(runner.permissions) { permission in
                    PermissionBanner(
                        command: permission.command,
                        detail: "\(permission.ticketID) · \(job.agent(forTicket: permission.ticketID)?.name ?? "Agent") ingin menjalankan perintah ini."
                    ) { choice in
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

    // MARK: - Ticket list

    private var ticketList: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                Text("Ticket").font(.nail(16, .bold))
                Spacer(minLength: 0)
                Text("\(job.tickets.count) ticket")
                    .font(.nail(13))
                    .foregroundStyle(Theme.secondary)
            }
            .frame(minHeight: 28)
            if job.tickets.isEmpty {
                Text(job.hasStarted ? "Ticket muncul setelah tahap Ticket disetujui." : "Ticket muncul setelah pekerjaan dimulai.")
                    .font(.nail(13))
                    .foregroundStyle(Theme.secondary)
                    .padding(.vertical, 8)
            }
            ForEach(job.tickets) { ticket in
                TicketRow(
                    job: job,
                    ticket: ticket,
                    activity: runner.activity[ticket.id]?.last,
                    onOpen: { model.select(.ticket(job: job.id, id: ticket.id)) },
                    onRetry: { model.retry(ticket.id, on: runner) }
                )
            }
        }
        .kitCard(padding: 22, radius: Theme.sectionRadius)
    }

    /// Saat satu dokumen menunggu persetujuan, panel memilih dokumen itu, bukan yang pertama.
    private var preferredDocument: String? {
        guard let stage = job.activeStage, stage.kind == .document,
              job.stageStatus[stage.id] == .waitingOwner else { return nil }
        return stage.id
    }

    private func ticketTone(_ ticket: Ticket) -> Badge.Tone {
        switch ticket.status {
        case .queued, .waitingQuota, .cancelled: .neutral
        case .running: .running
        case .needsOwner: .waiting
        case .merged: .success
        }
    }

    private func ticketSymbol(_ ticket: Ticket) -> String? {
        switch ticket.status {
        case .running: "play"
        case .waitingQuota: "hourglass"
        case .cancelled: "xmark"
        default: nil
        }
    }
}


/// Satu dokumen tahap yang menunggu persetujuan, ditampilkan selebar area utama
/// termasuk di jendela sempit.
private struct DocumentApprovalView: View {
    let job: Job
    let stage: Stage

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                Text(stage.name).font(.nail(16, .bold))
                Spacer(minLength: 8)
                Badge("Menunggu persetujuan", tone: .waiting)
            }
            if let text = job.documents[stage.id] {
                MarkdownText(text)
                    .padding(20)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .surface(RoundedRectangle(cornerRadius: 18, style: .continuous), .flat, fill: Theme.reading)
            } else {
                EmptyState(title: "Dokumen belum ada",
                           detail: "Isi muncul setelah agent selesai menulis.",
                           symbol: "doc.text")
            }
            Text("Baca dokumennya, lalu Setujui di bawah rel, atau Ulangi tahap kalau perlu ditulis lagi.")
                .font(.nail(12))
                .foregroundStyle(Theme.secondary)
        }
        .kitCard(padding: 22, radius: Theme.sectionRadius)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Dokumen \(stage.name), menunggu persetujuan")
    }
}
