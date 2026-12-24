import NailCore
import SwiftUI

/// One ticket in detail: its steps, last activity, findings, and the actions the engine
/// actually supports. Code-change contents are not shown because NailCore only reports
/// how many files changed; there is no diff to display yet.
struct TicketDetailView: View {
    let model: AppModel
    let runner: JobRunner
    let ticket: Ticket

    @State private var confirmStop = false

    private var job: Job { runner.job }
    private var live: Ticket { runner.liveTicket(ticket.id) ?? ticket }
    private var agent: AgentID {
        job.agent(forTicket: ticket.id) ?? .claude
    }
    private var permission: PendingPermission? {
        runner.permissions.first { $0.ticketID == ticket.id }
    }
    private var stages: [Stage] {
        job.workflow.stages.filter { $0.kind.isPerTicket }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 28) {
            VStack(alignment: .leading, spacing: 26) {
                if let permission {
                    PermissionBanner(
                        command: permission.command,
                        detail: "\(permission.ticketID) · \(agent.name) ingin menjalankan perintah ini."
                    ) { choice in
                        model.answer(permission, on: runner, choice.decision)
                    }
                }
                ProgressTracker(title: "Langkah \(ticket.id)", steps: steps)
                activityCard
                if !live.findings.isEmpty {
                    findingsCard
                }
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)

            actionCard
                .frame(width: 320)
        }
        .confirmationDialog("Hentikan \(ticket.id)?", isPresented: $confirmStop, titleVisibility: .visible) {
            Button("Hentikan", role: .destructive) {
                model.stop(ticket.id, on: runner)
            }
            Button("Batal", role: .cancel) {}
        } message: {
            Text("Ticket berhenti dan ditandai Dibatalkan. Tahap yang sedang berjalan dihentikan.")
        }
    }

    // MARK: - Steps

    private var steps: [TrackerStep] {
        let current = currentIndex
        let allDone = live.status == .merged
            || (live.currentStageID == nil && stages.allSatisfy { live.reachedStages.contains($0.id) })
        return stages.enumerated().map { index, stage in
            TrackerStep(stage.id, stage.name, state(index: index, current: current, allDone: allDone))
        }
    }

    /// Position of the ticket's current stage, or nil when no stage is running.
    private var currentIndex: Int? {
        guard let id = live.currentStageID else { return nil }
        return stages.firstIndex { $0.id == id }
    }

    private func state(index: Int, current: Int?, allDone: Bool) -> TrackerState {
        if allDone { return .done }
        if live.status == .cancelled {
            guard let current else { return .notStarted }
            if index == current { return .failed }
            return index < current ? .done : .notStarted
        }
        guard let current else { return .notStarted }
        if index < current { return .done }
        if index > current { return .notStarted }
        switch live.status {
        case .running: return .running
        case .needsOwner, .waitingQuota: return .waiting
        default: return .notStarted
        }
    }

    // MARK: - Activity

    @ViewBuilder
    private var activityCard: some View {
        let lines = runner.activity[ticket.id] ?? []
        if lines.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text("Aktivitas").font(.nail(16, .bold))
                Text("Belum ada aktivitas dari agent.")
                    .font(.nail(13))
                    .foregroundStyle(Theme.secondary)
            }
            .kitCard(padding: 22, radius: Theme.sectionRadius)
        } else {
            ToolCallGroup(label: "Aktivitas · \(lines.count) langkah") {
                ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                    ToolCallCard(name: line, summary: "Aktivitas agent", state: .done)
                }
            }
            .accessibilityLabel("Aktivitas agent, \(lines.count) langkah")
        }
    }

    private var findingsCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Text("Temuan").font(.nail(16, .bold))
                Spacer(minLength: 8)
                Badge("\(live.findings.count) perlu dicek", tone: .danger)
            }
            ForEach(Array(live.findings.enumerated()), id: \.offset) { _, finding in
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: "exclamationmark")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Theme.coralText)
                        .frame(width: 18)
                    Text(finding)
                        .font(.nail(14))
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .frame(minHeight: 36)
            }
            Text("Perbaiki lewat Ulangi tahap; temuan ini ikut dikirim ke agent.")
                .font(.nail(12))
                .foregroundStyle(Theme.secondary)
        }
        .kitCard(padding: 22, radius: Theme.sectionRadius)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Temuan, \(live.findings.count) perlu dicek")
    }

    // MARK: - Actions

    private var actionCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Tindakan").font(.nail(16, .bold))
            Text(reason)
                .font(.nail(13))
                .foregroundStyle(Theme.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                Text(agent.name).font(.nail(13, .semibold))
                Image(systemName: agent.symbol)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.secondary)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Dikerjakan \(agent.name)")

            VStack(alignment: .leading, spacing: 12) {
                KitButton("Ulangi tahap", symbol: "arrow.clockwise") {
                    model.retry(ticket.id, on: runner)
                }
                .disabled(!canRetry)
                .help(canRetry ? "Jalankan ulang tahap terakhir ticket ini" : retryHelp)

                KitButton("Hentikan", role: .destructive, symbol: "stop.fill") {
                    confirmStop = true
                }
                .disabled(!canStop)
                .help(canStop ? "Hentikan ticket ini" : "Ticket ini sudah selesai atau dibatalkan")
            }
            .accessibilityElement(children: .contain)
        }
        .kitCard(padding: 22, radius: Theme.sectionRadius)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Tindakan ticket \(ticket.id)")
    }

    private var canRetry: Bool {
        guard permission == nil else { return false }
        switch live.status {
        case .needsOwner, .waitingQuota: return true
        case .cancelled: return job.combinedTests == nil
        default: return false
        }
    }

    private var retryHelp: String {
        if permission != nil { return "Jawab kartu izin lebih dulu." }
        return "Ulangi hanya tersedia saat ticket menunggu Anda atau menunggu kuota."
    }

    private var canStop: Bool {
        return switch live.status {
        case .merged, .cancelled: false
        default: true
        }
    }

    private var reason: String {
        switch live.status {
        case .needsOwner(.permission(let command)):
            return "Ticket ini menunggu jawaban izin untuk \(command)."
        case .needsOwner(let reason):
            return reason.message
        case .waitingQuota(let stageID):
            return "Agent menunggu kuota di tahap \(stageName(stageID))."
        case .running(let stageID):
            return "\(agent.name) sedang mengerjakan \(stageName(stageID))."
        case .queued:
            if live.currentStageID != nil {
                return "Ticket antre menunggu giliran agent."
            }
            if !live.reachedStages.isEmpty {
                return "Semua tahap ticket selesai; ticket menunggu penggabungan."
            }
            if !live.dependsOn.isEmpty {
                return "Menunggu \(live.dependsOn.joined(separator: ", ")) selesai lebih dulu."
            }
            return "Ticket antre menunggu giliran agent."
        case .merged:
            return "Ticket sudah digabung ke branch pekerjaan."
        case .cancelled:
            return job.combinedTests == nil
                ? "Ticket dibatalkan. Selama tes gabungan belum berjalan, ticket ini masih bisa diulang."
                : "Ticket dibatalkan."
        }
    }

    private func stageName(_ id: String) -> String {
        job.stage(id)?.name ?? id
    }
}
