import NailCore
import SwiftUI

/// One ticket in detail: its steps, last activity, findings, and the actions the engine
/// actually supports. Code-change contents are not shown because NailCore only reports
/// how many files changed; there is no diff to display yet.
struct TicketDetailView: View {
    let model: AppModel
    let runner: JobRunner
    let ticket: Ticket

    @State private var tab = "aktivitas"
    @State private var showsTests = false
    @State private var confirmStop = false

    private var job: Job { runner.job }
    private var live: Ticket { runner.liveTicket(ticket.id) ?? ticket }
    private var stage: Stage? { job.stage(forTicket: ticket.id) }
    private var worker: String { stage?.worker ?? "Agent" }
    /// "QA · Claude · Sonnet"; tanpa peran cukup nama agent-nya.
    private var workerLine: String {
        guard let stage else { return worker }
        return ([worker] + (stage.role == nil ? [] : [stage.agent.name]) + (stage.usedModel.map { [Role.modelName($0)] } ?? []))
            .joined(separator: " · ")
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
                    PermissionBanner(permission, in: job) { choice in
                        model.answer(permission, on: runner, choice.decision)
                    }
                }
                ProgressTracker(title: "Langkah \(ticket.id)", steps: steps)
                if let changes = live.changes {
                    KitSegmented(selection: $tab, options: [KitOption("aktivitas", "Aktivitas"),
                                                            KitOption("perubahan", "Perubahan", detail: "\(changes.count)")],
                                 label: "Isi ticket")
                        .fixedSize()
                }
                if tab == "perubahan", let changes = live.changes {
                    TicketChangesView(changes: changes) { path in
                        guard let git = live.git, let folder = job.folder else { return nil }
                        return await model.readDiff(URL(filePath: folder, directoryHint: .isDirectory), git, path)
                    }
                } else {
                    activityCard
                }
                if let tests = live.tests { testsCard(tests) }
                if !live.findings.isEmpty {
                    findingsCard
                }
                if let suggestions = live.suggestions, !suggestions.isEmpty { suggestionsCard(suggestions) }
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
        let records = runner.records.filter { $0.ticketID == ticket.id }
        if records.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text("Aktivitas").font(.nail(16, .bold))
                Text("Belum ada aktivitas dari agent.")
                    .font(.nail(13))
                    .foregroundStyle(Theme.secondary)
            }
            .kitCard(padding: 22, radius: Theme.sectionRadius)
        } else {
            ActivityLog(job: job, records: records, entries: runner.log[ticket.id] ?? [], openWaits: runner.openWaits)
        }
    }

    /// Tes yang dijalankan Nail sendiri, bukan laporan agent.
    @ViewBuilder
    private func testsCard(_ tests: TestRun) -> some View {
        if let command = tests.command {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Hasil tes").font(.nail(16, .bold)).fixedSize()
                        Text(command).font(.nailMono(12)).foregroundStyle(Theme.secondary).lineLimit(1).help(command)
                    }
                    Spacer(minLength: 8)
                    Badge(tests.passed ? "Lulus" : "Gagal", tone: tests.passed ? .success : .danger).fixedSize()
                    if tests.passed, !tests.output.isEmpty {
                        KitButton(showsTests ? "Tutup" : "Lihat", compact: true) { showsTests.toggle() }
                            .fixedSize()
                            .accessibilityLabel(showsTests ? "Tutup keluaran tes" : "Lihat keluaran tes")
                    }
                }
                if !tests.output.isEmpty, showsTests || !tests.passed { CommandOutput(text: tests.output) }
            }
            .kitCard(padding: 22, radius: Theme.sectionRadius)
        } else {
            Badge("tanpa tes otomatis")
        }
    }

    /// Tidak menghalangi ticket, jadi terpisah dari Temuan.
    private func suggestionsCard(_ items: [String]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Saran").font(.nail(16, .bold))
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                Text(item).font(.nail(14)).fixedSize(horizontal: false, vertical: true)
            }
            Text("Tidak wajib dikerjakan. Tulis di Coba kalau ingin menjadikannya ticket.")
                .font(.nail(12)).foregroundStyle(Theme.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .kitCard(padding: 22, radius: Theme.sectionRadius)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Saran, \(items.count)")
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
                        .foregroundStyle(Theme.danger)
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
                Text(workerLine).font(.nail(13, .semibold))
                Image(systemName: stage?.workerSymbol ?? "questionmark")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.secondary)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Dikerjakan \(workerLine)")

            VStack(alignment: .leading, spacing: 12) {
                if canRetry, live.git != nil {
                    KitButton(live.isPassed ? "Gabung lagi" : "Lanjutkan", role: .primary, symbol: "play.fill") {
                        model.resume(ticket.id, on: runner)
                    }
                    .help("Lanjutkan dari hasil terakhir ticket ini")
                }
                if !live.isPassed {
                    KitButton("Ulangi tahap", symbol: "arrow.clockwise") {
                        model.retry(ticket.id, on: runner)
                    }
                    .disabled(!canRetry)
                    .help(canRetry ? "Kembalikan ke awal tahap ini, lalu kerjakan ulang" : retryHelp)
                }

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
        // Hasilnya sedang digabung, jadi sudah terlambat untuk dihentikan.
        default: runner.mergingTicket != live.id
        }
    }

    private var reason: String {
        switch live.status {
        case .needsOwner(.permission(let command)), .needsOwner(.site(let command)):
            return "Ticket ini menunggu jawaban izin untuk \(command)."
        case .needsOwner(.interrupted) where live.git != nil:
            return "Ticket ini terhenti sebelum selesai, misalnya karena Nail ditutup. Hasilnya masih ada."
        case .needsOwner(let reason):
            return reason.message
        case .waitingQuota(let stageID):
            return "Agent menunggu kuota di tahap \(stageName(stageID))."
        case .running(let stageID):
            return "\(worker) sedang mengerjakan \(stageName(stageID))."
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
