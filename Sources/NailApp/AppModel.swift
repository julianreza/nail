import Foundation
import NailCore
import Observation

/// Isi seluruh layar: pekerjaan yang sedang dibuka, pilihan di sidebar, dan tindakan
/// yang dipakai tombol. Tampilan hanya membaca ini dan memanggil tindakannya, supaya
/// tidak ada status mesin yang disalin menjadi teks di tampilan.
@MainActor @Observable
final class AppModel {
    /// Apa yang sedang dibuka.
    ///
    /// `ticket`, `workflows`, dan `agents` dibuat sekarang karena disebut rencana, tetapi
    /// baru dipakai Task 9 sampai 11; Task 8 baru memilih pekerjaan.
    enum Selection: Hashable {
        case job(UUID)
        case ticket(job: UUID, id: String)
        case workflows
        case agents
    }

    var runners: [JobRunner]
    var workflows: [Workflow]
    var selection: Selection?
    /// Batas agent bersamaan untuk pekerjaan yang dibuat app.
    /// Pekerjaan contoh datang dari `DemoData`, yang membuat batasnya sendiri di NailCore.
    let slots: AgentSlots

    init(runners: [JobRunner] = [], workflows: [Workflow] = Workflow.builtIns,
         selection: Selection? = nil, slots: AgentSlots = AgentSlots()) {
        self.runners = runners
        self.workflows = workflows
        self.selection = selection ?? runners.first.map { Selection.job($0.id) }
        self.slots = slots
    }

    /// Pekerjaan contoh dari NailCore, supaya layar bisa dinilai tanpa kuota.
    static func demo(speed: Double) -> AppModel {
        AppModel(runners: DemoData.runners(speed: speed))
    }

    // MARK: - Membaca

    /// Semua yang menunggu pemilik, dari semua pekerjaan.
    var attention: [Attention] { NailCore.attention(in: runners) }

    /// Pekerjaan yang sedang dibuka.
    var selected: JobRunner? {
        switch selection {
        case .job(let id), .ticket(let id, _): runners.first { $0.id == id }
        case .workflows, .agents, nil: nil
        }
    }

    /// Pekerjaan dikelompokkan menurut project, urut kemunculannya. `query` menyaring
    /// menurut nama project, judul pekerjaan, atau id dan judul ticket.
    func projects(matching query: String = "") -> [Project] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        var groups: [Project] = []
        for runner in runners where matches(runner.job, needle) {
            if let index = groups.firstIndex(where: { $0.name == runner.job.project }) {
                groups[index].jobs.append(runner)
            } else {
                groups.append(Project(name: runner.job.project, jobs: [runner]))
            }
        }
        return groups
    }

    struct Project: Identifiable {
        var id: String { name }
        let name: String
        var jobs: [JobRunner]
    }

    private func matches(_ job: Job, _ needle: String) -> Bool {
        guard !needle.isEmpty else { return true }
        return job.title.localizedCaseInsensitiveContains(needle)
            || job.project.localizedCaseInsensitiveContains(needle)
            || job.tickets.contains {
                $0.id.localizedCaseInsensitiveContains(needle) || $0.title.localizedCaseInsensitiveContains(needle)
            }
    }

    // MARK: - Tindakan tombol

    /// Tombol keputusan di bawah rel: Setujui, Lanjut, Puas, atau Gabung.
    func decide(_ decision: JobDecision, on runner: JobRunner) {
        switch decision {
        case .approve(let stageID), .satisfied(let stageID):
            runner.send(.approved(stageID: stageID))
        case .proceed(let stageID):
            runner.acceptConversation(stageID: stageID)
        case .merge:
            runner.send(.mergeConfirmed)
        }
    }

    /// Tombol di kartu izin: Izinkan sekali, Izinkan untuk project ini, Tolak.
    func answer(_ permission: PendingPermission, on runner: JobRunner, _ choice: PermissionDecision) {
        runner.answer(permission, choice)
    }

    /// Tombol Ulangi pada ticket yang Butuh Anda.
    func retry(_ ticketID: String, on runner: JobRunner) {
        runner.send(.ticketRetried(ticketID: ticketID))
    }
}

// MARK: - Keputusan pemilik

/// Keputusan yang menunggu pemilik pada satu pekerjaan. Selalu diturunkan dari status
/// mesin, bukan disimpan di tampilan.
enum JobDecision: Equatable {
    case approve(stageID: String)
    case proceed(stageID: String)
    case satisfied(stageID: String)
    case merge

    /// Judul tombolnya.
    var button: String {
        switch self {
        case .approve: "Setujui"
        case .proceed: "Lanjut"
        case .satisfied: "Puas"
        case .merge: "Gabung"
        }
    }

    /// Kalimat yang menemani tombolnya.
    func caption(in job: Job) -> String {
        switch self {
        case .approve(let id): "\(job.stage(id)?.name ?? id) menunggu persetujuan Anda."
        case .proceed(let id): "\(job.stage(id)?.name ?? id) sudah punya draf. Lanjutkan?"
        case .satisfied(let id): "Tes gabungan selesai. Nilai hasil \(job.stage(id)?.name ?? id)."
        case .merge: "Semua ticket lulus. Gabung ke branch utama?"
        }
    }
}

extension Job {
    /// Keputusan yang menunggu pemilik, atau nil kalau mesin sedang bekerja.
    var ownerDecision: JobDecision? {
        if phase == .readyToMerge { return .merge }
        for stage in workflow.stages where stageStatus[stage.id] == .waitingOwner {
            switch stage.kind {
            case .conversation: return .proceed(stageID: stage.id)
            case .tryOut: return .satisfied(stageID: stage.id)
            case .document, .ticketSplit: return .approve(stageID: stage.id)
            case .work, .check: return nil
            }
        }
        return nil
    }

    /// Kalimat pendek keadaan pekerjaan, untuk baris di sidebar.
    var statusLine: String {
        if phase == .merged || phase == .completed { return "Selesai" }
        if phase == .readyToMerge { return "Siap digabung" }
        let items = pipeline(for: self)
        let active = items.first { item in
            switch item.status {
            case .running, .waitingOwner, .waitingQuota, .failed: true
            default: false
            }
        }
        return active?.name ?? "Antre"
    }

    /// Agent yang mengerjakan ticket ini. Ticket yang sudah digabung tidak punya tahap
    /// berjalan lagi, jadi dipakai agent tahap Kerja alurnya.
    func agent(forTicket id: String) -> AgentID? {
        tickets.first { $0.id == id }?.currentStageID.flatMap(stage)?.agent
            ?? workflow.stages.first { $0.kind == .work }?.agent
    }
}

extension StageStatus {
    /// Kata Indonesia untuk status tahap, dipakai label pembaca layar dan baris status.
    var label: String {
        switch self {
        case .notStarted: "belum mulai"
        case .running: "sedang berjalan"
        case .waitingOwner: "menunggu Anda"
        case .done: "selesai"
        case .needsReview: "perlu ditinjau"
        case .skipped: "dilewati"
        case .waitingQuota: "menunggu kuota"
        case .failed(let message): message
        }
    }
}
