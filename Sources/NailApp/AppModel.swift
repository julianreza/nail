import Foundation
import NailCloud
import NailCore
import NailStore
import Observation

/// Isi seluruh layar: pekerjaan yang sedang dibuka, pilihan di sidebar, dan tindakan
/// yang dipakai tombol. Tampilan hanya membaca ini dan memanggil tindakannya, supaya
/// tidak ada status mesin yang disalin menjadi teks di tampilan.
@MainActor @Observable
final class AppModel {
    /// Apa yang sedang dibuka.
    enum Selection: Hashable {
        case job(UUID)
        case ticket(job: UUID, id: String)
        case dashboard
        /// Layar Pekerjaan selama belum ada satu pun pekerjaan.
        case jobs
        case attention
        case workflows
        case team
        case timeline
        case schedule
        case settings
    }

    var runners: [JobRunner]
    var workflows: [Workflow]
    /// Peran yang bisa memegang tahap (AppTeam.swift).
    var team = Role.builtIns
    private(set) var selection: Selection? {
        didSet {
            openedStageID = nil
            if let selected { lastJobID = selected.id }
        }
    }
    /// Tahap selesai yang dibuka lagi dari rel, hanya untuk dibaca. Pindah layar menutupnya.
    private(set) var openedStageID: String?
    /// Panel percakapan di layar pekerjaan; tertutup lagi saat layarnya berganti.
    var showsChat = false
    /// Pekerjaan yang terakhir dibuka; menu Pekerjaan kembali ke sini.
    @ObservationIgnored private var lastJobID: UUID?
    /// Diisi saat layar Alur punya perubahan yang belum disimpan.
    @ObservationIgnored var editorHasUnsaved: (() -> Bool)?
    @ObservationIgnored var discardEditor: (() -> Void)?
    var pendingSelection: Selection?
    var showsDiscardPrompt = false
    /// Batas agent bersamaan, satu untuk semua pekerjaan, termasuk pekerjaan contoh.
    let slots: AgentSlots
    /// Agent palsu untuk pekerjaan yang dibuat dari layar Pekerjaan baru.
    let adapters: [AgentID: any AgentAdapter]

    /// Teks yang belum dikirim, disimpan per pekerjaan dan per tahap supaya tidak
    /// terbawa ke pekerjaan lain dan tidak hilang saat pindah layar.
    private var composerText: [ComposerKey: String] = [:]
    /// Jawaban yang belum dikirim, beserta pertanyaannya supaya tidak terbawa ke pertanyaan baru.
    private var answerDrafts: [ComposerKey: AnswerDraft] = [:]

    /// Isi formulir Pekerjaan baru, disimpan di sini supaya sheet bisa ditutup tanpa
    /// kehilangan ketikan.
    var showsNewJob = false
    var newJobText = ""
    /// Tema untuk pekerjaan baru; `original` berarti Claude yang menentukan.
    var newJobTheme = DesignTheme.original
    var newJobProject = ""
    var newJobWorkflowID: String?

    // Pencarian cepat (AppFeatures.swift).
    var showsPalette = false
    var openDocument: OpenDocument?
    /// Alur yang diminta dibuka; layar Alur mengosongkannya setelah dipakai.
    var requestedWorkflowID: String?
    var requestedStageID: String?

    var toasts: [KitToast] = []

    /// Rentang kepergian terakhir yang ringkasannya belum ditutup.
    var away: DateInterval?
    @ObservationIgnored var leftAt: Date?
    @ObservationIgnored var attentionWhenLeft: Set<String> = []

    var scheduled: [ScheduledStart] = []
    /// Pilihan di layar Jadwal, menurut `Schedulable.id`.
    var schedulePicks: Set<String> = []
    @ObservationIgnored var sleepBlocker: (any NSObjectProtocol)?

    /// Project nyata. Project contoh tidak memiliki folder.
    var folders: [ProjectFolder] = []
    /// Nil berarti tidak ada yang dibaca maupun disimpan: untuk foto dan pemeriksaan, atau karena
    /// datanya tidak bisa dibuka (lihat `storeProblem`).
    @ObservationIgnored var store: NailDatabase?
    /// Masalah penyimpanan yang tetap terlihat di dashboard sampai Nail dibuka lagi, satu per baris.
    var storeProblem: String?
    @ObservationIgnored let agentsForFolder: (URL) -> [AgentID: any AgentAdapter]
    /// Project dan pekerjaan yang terakhir gagal disimpan.
    @ObservationIgnored var unsaved: Set<Unsaved> = []
    /// Perubahan alur terakhir belum masuk ke database.
    @ObservationIgnored var workflowsPending = false
    @ObservationIgnored var teamPending = false
    /// Kegagalan menyimpan tim sudah dikabarkan.
    @ObservationIgnored var teamFailed = false
    @ObservationIgnored var teamWrite: Task<Void, Never>?
    @ObservationIgnored var isQuitting = false

    // Develop (AppDevelop.swift).
    /// Yang harus diselesaikan pemilik sebelum ticket bisa dikerjakan, per pekerjaan.
    var setups: [UUID: Readiness] = [:]
    /// Pekerjaan yang sedang diperiksa atau dimulai.
    var starting: Set<UUID> = []
    /// Hasil "Coba dulu" per folder project.
    var trials: [String: ProfileTrial] = [:]
    @ObservationIgnored var trialWork: [String: Task<(setup: TestRun?, tests: TestRun?), Never>] = [:]
    /// Memeriksa Claude yang terpasang sebelum ticket pertama; alasannya kalau belum bisa dipakai. Memakai sedikit
    /// kuota, jadi hanya app yang dibuka pemilik yang mengisinya.
    @ObservationIgnored var claudeCheck: () async -> Readiness? = { nil }
    /// Perubahan satu file; diganti untuk foto layar.
    @ObservationIgnored var readDiff: (URL, TicketGit, String) async -> String? = AppModel.diff

    // Salinan di Supabase (AppCloud.swift).
    /// Nil tanpa `store`, tanpa konfigurasi, dan di mode pemeriksaan.
    var cloud: CloudSync?
    /// Nil sampai login yang tersimpan selesai diperiksa.
    var cloudStatus: CloudStatus?
    /// Bisa nil walau masih login, mis. dibuka tanpa internet.
    var cloudUser: CloudUser?
    var isCloudSessionSaved = true
    var isSigningInToCloud = false
    /// Alasan login terakhir gagal.
    var cloudLoginProblem: String?
    /// Kabar untuk `cloud`, urut penyimpanannya. Isinya daftar alur yang baru, atau nil.
    @ObservationIgnored var cloudChanges: AsyncStream<[Workflow]?>.Continuation?

    private(set) var settings: AppSettings
    /// `nil` berarti setelan tidak dibaca dan tidak disimpan, untuk foto dan pemeriksaan.
    @ObservationIgnored private let defaults: UserDefaults?

    enum Unsaved: Hashable {
        case folders
        case job(UUID)
    }

    private struct AnswerDraft {
        let questions: [AgentQuestion]
        let answers: [Int: QuestionAnswer]
    }

    struct ComposerKey: Hashable {
        let jobID: UUID
        let stageID: String
    }

    init(runners: [JobRunner] = [], selection: Selection? = nil, slots: AgentSlots = AgentSlots(),
         adapters: [AgentID: any AgentAdapter] = DemoData.adapters(speed: 0),
         settings: AppSettings = AppSettings(), defaults: UserDefaults? = nil,
         store: NailDatabase? = nil, storeProblem: String? = nil,
         agentsForFolder: @escaping (URL) -> [AgentID: any AgentAdapter] = AppModel.folderAgents) {
        self.runners = runners
        workflows = Self.baseWorkflows(settings)
        self.selection = selection ?? runners.first.map { Selection.job($0.id) }
        self.slots = slots
        self.adapters = adapters
        self.settings = settings
        self.defaults = defaults
        self.store = store
        self.storeProblem = storeProblem
        self.agentsForFolder = agentsForFolder
        restore()
    }

    /// Nail yang dibuka pemilik: hanya pekerjaannya sendiri, tanpa pekerjaan dan agent contoh.
    static func owner(defaults: UserDefaults? = nil, store: NailDatabase? = nil, storeProblem: String? = nil,
                      agentsForFolder: @escaping (URL) -> [AgentID: any AgentAdapter] = AppModel.folderAgents) -> AppModel {
        let settings = defaults.map { AppSettings(from: $0) } ?? AppSettings()
        return AppModel(slots: AgentSlots(limit: settings.agentLimit), adapters: [:], settings: settings, defaults: defaults,
                        store: store, storeProblem: storeProblem, agentsForFolder: agentsForFolder)
    }

    /// Pekerjaan contoh dari NailCore untuk pemeriksaan dan foto, supaya layar bisa dinilai tanpa kuota.
    static func demo(speed: Double, defaults: UserDefaults? = nil,
                     store: NailDatabase? = nil, storeProblem: String? = nil,
                     agentsForFolder: @escaping (URL) -> [AgentID: any AgentAdapter] = AppModel.folderAgents) -> AppModel {
        let settings = defaults.map { AppSettings(from: $0) } ?? AppSettings()
        let slots = AgentSlots(limit: settings.agentLimit)
        var adapters = DemoData.adapters(speed: speed)
        // Pekerjaan contoh tetap memakai agent contoh; Stitch hanya untuk pekerjaan baru.
        adapters[.stitch] = StitchAdapter(client: StitchClient(key: { await StitchKey.read() }), readsDocuments: false) {
            try await DesignLocalizer.localize($0)
        }
        return AppModel(runners: DemoData.runners(speed: speed, slots: slots),
                        slots: slots, adapters: adapters, settings: settings, defaults: defaults,
                        store: store, storeProblem: storeProblem, agentsForFolder: agentsForFolder)
    }

    // MARK: - Membaca

    /// Semua yang menunggu pemilik, dari semua pekerjaan.
    var attention: [Attention] { NailCore.attention(in: runners) }

    /// Pekerjaan yang sedang dibuka.
    var selected: JobRunner? {
        switch selection {
        case .job(let id), .ticket(let id, _): runners.first { $0.id == id }
        case .dashboard, .jobs, .attention, .workflows, .team, .timeline, .schedule, .settings, nil: nil
        }
    }

    /// Pekerjaan atau ticket yang dibuka tetap berada di layar Pekerjaan.
    var isInJobs: Bool {
        switch selection {
        case .jobs, .job, .ticket: true
        default: false
        }
    }

    /// Ticket yang sedang dibuka, kalau layarnya layar rinci ticket.
    var selectedTicketID: String? {
        if case .ticket(_, let id) = selection { return id }
        return nil
    }

    /// Ticket yang menunggu pemilik, dari semua pekerjaan.
    var openTickets: Int {
        runners.reduce(0) { total, runner in
            total + runner.job.tickets.filter { if case .needsOwner = $0.status { true } else { false } }.count
        }
    }

    /// Pindah layar. Kalau layar Alur punya perubahan yang belum disimpan, tanya dulu.
    func select(_ next: Selection?) {
        guard next != .workflows, selection == .workflows, editorHasUnsaved?() == true else {
            selection = next
            return
        }
        pendingSelection = next
        showsDiscardPrompt = true
    }

    func confirmDiscard() {
        discardEditor?()
        selection = pendingSelection
        pendingSelection = nil
        showsDiscardPrompt = false
    }

    func cancelDiscard() {
        pendingSelection = nil
        showsDiscardPrompt = false
    }

    /// Layar Pekerjaan, di pekerjaan yang terakhir dibuka.
    func showJobs() {
        let runner = runners.first { $0.id == lastJobID } ?? runners.first
        select(runner.map { .job($0.id) } ?? .jobs)
    }

    /// Pindah ke pekerjaan pertama di project lain.
    func showProject(_ name: String) {
        guard name != selected?.job.project, let runner = runners.first(where: { $0.job.project == name }) else { return }
        select(.job(runner.id))
    }

    /// Menampilkan apa yang sedang menunggu pemilik.
    func showAttention() {
        select(.attention)
    }

    /// Pintu masuk Setting. Pencarian cepat ditutup supaya layarnya terlihat.
    func openSettings() {
        showsPalette = false
        select(.settings)
    }

    /// Membuka pekerjaan atau ticket yang tepat dari satu entri "Butuh Anda".
    func open(_ attention: Attention) {
        if let ticketID = attention.ticketID {
            select(.ticket(job: attention.jobID, id: ticketID))
        } else {
            select(.job(attention.jobID))
        }
    }

    // MARK: - Setelan

    func setAgentLimit(_ limit: Int) {
        settings.agentLimit = limit
        if let defaults { settings.save(to: defaults) }
        // Dibaca saat Task berjalan, supaya tekanan cepat tidak berakhir di angka lama.
        Task { await slots.setLimit(settings.agentLimit) }
    }

    func setKeepsAwake(_ on: Bool) {
        settings.keepsAwake = on
        if let defaults { settings.save(to: defaults) }
        updateSleep()
    }

    /// Alur pustaka ikut berubah, jadi pilihannya terlihat di layar Alur dan di pekerjaan baru.
    func setUsesStitch(_ on: Bool) {
        settings.usesStitch = on
        if let defaults { settings.save(to: defaults) }
        workflows = workflows.map { $0.designed(by: on ? .stitch : .claude) }
        keepWorkflows("Perubahan Stitch pada alur")
    }

    func setAppearance(_ appearance: AppAppearance) {
        settings.appearance = appearance
        if let defaults { settings.save(to: defaults) }
        applyAppearance()
    }

    // MARK: - Teks yang belum dikirim

    func text(for jobID: UUID, stageID: String) -> String {
        composerText[ComposerKey(jobID: jobID, stageID: stageID)] ?? ""
    }

    func setText(_ text: String, jobID: UUID, stageID: String) {
        composerText[ComposerKey(jobID: jobID, stageID: stageID)] = text
    }

    func answers(to questions: [AgentQuestion], jobID: UUID, stageID: String) -> [Int: QuestionAnswer] {
        guard let draft = answerDrafts[ComposerKey(jobID: jobID, stageID: stageID)],
              draft.questions == questions else { return [:] }
        return draft.answers
    }

    func setAnswers(_ answers: [Int: QuestionAnswer], to questions: [AgentQuestion], jobID: UUID, stageID: String) {
        answerDrafts[ComposerKey(jobID: jobID, stageID: stageID)] =
            answers.isEmpty ? nil : AnswerDraft(questions: questions, answers: answers)
    }

    // MARK: - Pekerjaan baru

    /// Project nyata lebih dulu, lalu project contoh.
    var projectNames: [String] {
        var names = folders.map(\.name)
        for runner in runners where !names.contains(runner.job.project) {
            names.append(runner.job.project)
        }
        return names
    }

    /// Tanpa agent contoh, pekerjaan baru hanya bisa dibuat di folder.
    var needsFolder: Bool { adapters.isEmpty }

    func beginNewJob(project: String? = nil) {
        newJobText = ""
        newJobTheme = .original
        newJobWorkflowID = nil
        newJobProject = project ?? projectNames.first ?? ""
        showsNewJob = true
    }

    /// Membuat pekerjaan. Project berfolder dikerjakan Claude asli, project contoh oleh agent contoh.
    @discardableResult
    func startJob(project: String, title: String, request: String, workflow: Workflow, theme: DesignTheme? = nil) -> JobRunner {
        let runner = addJob(project: project, title: title, request: request, workflow: workflow, theme: theme)
        select(.job(runner.id))
        start(runner)
        return runner
    }

    /// Membuat pekerjaan tanpa memulainya, lalu membuka Jadwal dengan pekerjaan itu terpilih.
    func prepareSchedule(project: String, title: String, request: String, workflow: Workflow, theme: DesignTheme? = nil) {
        let runner = addJob(project: project, title: title, request: request, workflow: workflow, theme: theme)
        schedulePicks = [Self.scheduleKey(runner.id, nil)]
        select(.schedule)
    }

    private func addJob(project: String, title: String, request: String, workflow: Workflow, theme: DesignTheme?) -> JobRunner {
        let folder = folder(named: project)
        let job = Job(project: project, title: title, request: request, workflow: workflow.staffed(by: team),
                      folder: folder?.path, theme: theme)
        let runner = JobRunner(job: job, adapters: folder.map { agentsForFolder($0.url) } ?? adapters,
                               slots: slots, operations: operations(for: folder?.url))
        insert(runner)
        showsNewJob = false
        return runner
    }

    /// Alur bawaan menurut setelan Stitch. Yang disimpan hanya selisih pustaka terhadap ini.
    static func baseWorkflows(_ settings: AppSettings) -> [Workflow] {
        Workflow.builtIns.map { settings.usesStitch ? $0.designed(by: .stitch) : $0 }
    }

    /// Menyimpan alur pustaka; alur buatan tetap ada setelah app dibuka lagi.
    func saveWorkflow(_ workflow: Workflow) {
        if let index = workflows.firstIndex(where: { $0.id == workflow.id }) {
            workflows[index] = workflow
        } else {
            workflows.append(workflow)
        }
        if keepWorkflows("Alur \(workflow.name)") { toast("Alur \(workflow.name) disimpan") }
    }

    /// Tombol "Pulihkan alur bawaan".
    func restoreWorkflows() {
        workflows = Self.baseWorkflows(settings)
        keepWorkflows("Pemulihan alur bawaan")
    }

    func deleteWorkflow(_ id: String) {
        guard let index = workflows.firstIndex(where: { $0.id == id }) else { return }
        let removed = workflows.remove(at: index)
        let undo = {
            self.workflows.insert(removed, at: min(index, self.workflows.count))
            self.keepWorkflows("Pengembalian alur \(removed.name)")
        }
        if keepWorkflows("Penghapusan alur \(removed.name)", actionTitle: "Urungkan", action: { undo() }) {
            toast("Alur \(removed.name) dihapus", symbol: "trash", actionTitle: "Urungkan") { undo() }
        }
    }

    /// Pekerjaan dikelompokkan menurut project, urut kemunculannya.
    var projects: [Project] {
        var groups: [Project] = []
        for runner in runners {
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

    // MARK: - Tindakan tombol

    /// Tombol keputusan di bawah rel: Setujui, Lanjut, Puas, atau Gabung.
    func decide(_ decision: JobDecision, on runner: JobRunner) {
        switch decision {
        case .approve(let stageID) where runner.job.isPlanSaved && runner.job.stage(stageID)?.kind == .ticketSplit:
            Task { await begin(runner) }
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

    /// Tombol Lanjutkan: hasil yang sudah ada di ticket ini dipakai lagi.
    func resume(_ ticketID: String, on runner: JobRunner) {
        runner.send(.ticketContinued(ticketID: ticketID))
    }

    /// Tombol "Lanjutkan semua" setelah kuota tersedia lagi.
    func resumeQuota(on runner: JobRunner) {
        runner.send(.quotaResumed)
    }

    /// Tombol Ulangi pada tahap yang gagal atau menunggu kuota.
    func rerun(_ stageID: String, on runner: JobRunner) {
        runner.send(.stageRerun(stageID: stageID))
    }

    /// Tombol Lewati pada tahap opsional.
    func skip(_ stageID: String, on runner: JobRunner) {
        runner.send(.skipped(stageID: stageID))
    }

    /// Tombol "Sudah sesuai" pada tahap yang ditandai perlu ditinjau.
    func confirmReview(_ stageID: String, on runner: JobRunner) {
        runner.send(.reviewConfirmed(stageID: stageID))
    }

    /// Mengganti agent tahap. Hanya berlaku sebelum tahap mulai, saat gagal, atau menunggu kuota.
    func changeAgent(_ agent: AgentID, stageID: String, on runner: JobRunner) {
        runner.changeAgent(agent, stageID: stageID)
    }

    /// Tombol Hentikan pada satu ticket: ticket berhenti dan ditandai Dibatalkan.
    func stop(_ ticketID: String, on runner: JobRunner) {
        runner.send(.ticketCancelled(ticketID: ticketID))
        toast("\(ticketID) dihentikan", symbol: "stop.fill")
    }

    /// Tombol "Jadikan ticket" pada layar Coba. Catatan kosong diabaikan.
    func sendFeedback(_ note: String, on runner: JobRunner) {
        runner.send(.tryOutFeedback(note))
    }

    /// Kembali dari rinci ticket ke pekerjaannya.
    func showJob(_ id: UUID) {
        select(.job(id))
    }

    /// Membuka layar tahap yang sudah selesai; menekan tahap yang sama menutupnya.
    func toggleStage(_ stageID: String, jobID: UUID) {
        let next = openedStageID == stageID ? nil : stageID
        select(.job(jobID))
        openedStageID = next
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

    /// Tahap yang dimaksud, kalau keputusan ini milik satu tahap.
    var stageID: String? {
        switch self {
        case .approve(let id), .proceed(let id), .satisfied(let id): id
        case .merge: nil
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
    /// Tahap bukan per ticket yang sedang berjalan atau menunggu, urut alur.
    /// Dipakai layar pekerjaan untuk memilih isi: percakapan, rencana ticket, Coba, atau daftar ticket.
    var activeStage: Stage? {
        for stage in workflow.stages where !stage.kind.isPerTicket {
            switch stageStatus[stage.id] ?? .notStarted {
            case .running, .waitingOwner, .needsReview, .waitingQuota, .failed:
                return stage
            default:
                continue
            }
        }
        return nil
    }

    /// Alasan tahap selain Percakapan butuh pemilik, untuk kalimat di bilah keputusan.
    var stagePrompt: StagePrompt? {
        for stage in workflow.stages where !stage.kind.isPerTicket {
            switch stageStatus[stage.id] ?? .notStarted {
            case .failed(let message):
                return StagePrompt(stageID: stage.id, name: stage.name,
                                   reason: "\(stage.name) gagal: \(message) Ulangi tahap ini?",
                                   canRerun: true, canConfirm: false, canSkip: stage.isOptional,
                                   skipHint: skipHint(stage))
            case .waitingQuota:
                return StagePrompt(stageID: stage.id, name: stage.name,
                                   reason: "\(stage.name) menunggu kuota agent. Ulangi saat kuota tersedia?",
                                   canRerun: true, canConfirm: false, canSkip: stage.isOptional,
                                   skipHint: skipHint(stage))
            case .needsReview:
                return StagePrompt(stageID: stage.id, name: stage.name,
                                   reason: "Dokumen sebelumnya berubah, jadi hasil \(stage.name) perlu ditinjau.",
                                   canRerun: true, canConfirm: true, canSkip: false, skipHint: nil)
            default:
                continue
            }
        }
        return nil
    }

    /// Akibat melewati tahap opsional, ditulis di dekat tombol Lewati.
    private func skipHint(_ stage: Stage) -> String? {
        guard stage.isOptional else { return nil }
        return "Kalau dilewati, \(stage.name) tidak dijalankan dan tahap berikutnya langsung dibuka."
    }

    /// Kalimat pendek keadaan pekerjaan, untuk baris di sidebar.
    var statusLine: String {
        if phase == .merged || phase == .completed { return "Selesai" }
        if phase == .readyToMerge { return "Siap digabung" }
        if !hasStarted { return "Belum dimulai" }
        if phase == .merging { return "Menggabung" }
        if isPlanSaved { return "Rencana siap" }
        let items = pipeline(for: self)
        let active = items.first { item in
            switch item.status {
            case .running, .waitingOwner, .waitingQuota, .failed: true
            default: false
            }
        }
        return active?.name ?? "Antre"
    }

    /// Tahap ticket ini sekarang, untuk nama yang mengerjakannya. Ticket yang sudah digabung
    /// tidak punya tahap berjalan lagi, jadi dipakai tahap Kerja alurnya.
    func stage(forTicket id: String) -> Stage? {
        tickets.first { $0.id == id }?.currentStageID.flatMap(stage)
            ?? workflow.stages.first { $0.kind == .work }
    }

    /// Nama yang tampil untuk satu jalan: perannya, atau agent-nya kalau tahapnya sudah tidak ada.
    func worker(of record: RunRecord) -> String { stage(record.stageID)?.worker ?? record.agent.name }
}

/// Tahap yang gagal, menunggu kuota, atau perlu ditinjau, beserta tindakan yang tersedia.
struct StagePrompt: Identifiable, Equatable {
    var id: String { stageID }
    let stageID: String
    let name: String
    let reason: String
    let canRerun: Bool
    let canConfirm: Bool
    let canSkip: Bool
    let skipHint: String?
}

extension JobRunner {
    /// Keputusan yang menunggu pemilik. Percakapan hanya menawarkan Lanjut setelah ada draf.
    var ownerDecision: JobDecision? {
        if job.phase == .readyToMerge { return .merge }
        for stage in job.workflow.stages where !stage.kind.isPerTicket {
            guard job.stageStatus[stage.id] == .waitingOwner else { continue }
            switch stage.kind {
            case .conversation:
                guard drafts[stage.id]?.isEmpty == false else { continue }
                return .proceed(stageID: stage.id)
            case .tryOut:
                return .satisfied(stageID: stage.id)
            case .document, .ticketSplit:
                return .approve(stageID: stage.id)
            case .work, .check:
                continue
            }
        }
        return nil
    }

    /// Apakah tombol keputusan boleh ditekan sekarang.
    func canRun(_ decision: JobDecision) -> Bool {
        switch decision {
        case .proceed(let stageID):
            return !thinking.contains(stageID) && drafts[stageID]?.isEmpty == false
        case .approve(let stageID):
            guard job.stage(stageID)?.kind == .ticketSplit else { return true }
            return !checkTicketPlan(job.tickets, specPoints: job.specPoints).contains(where: \.blocksApproval)
        case .satisfied(let stageID):
            return job.combinedTests != nil && !thinking.contains(stageID)
        case .merge:
            return true
        }
    }

    /// Kalimat yang menemani tombol; menyebut alasan kalau tombolnya belum bisa dipakai.
    func caption(for decision: JobDecision) -> String {
        switch decision {
        case .approve(let stageID):
            if job.stage(stageID)?.kind == .ticketSplit,
               let issue = checkTicketPlan(job.tickets, specPoints: job.specPoints).first(where: \.blocksApproval) {
                return "Daftar ticket belum bisa disetujui: \(issue.message)"
            }
            let unsent = unsentComments(stageID: stageID)
            if unsent > 0 {
                return "Masih ada \(unsent) komentar yang belum dikirim. Setujui tanpa revisi?"
            }
            return "\(job.stage(stageID)?.name ?? stageID) menunggu persetujuan Anda."
        case .proceed(let stageID):
            if thinking.contains(stageID) {
                return "Agent sedang menjawab. Tunggu balasannya sebelum menekan Lanjut."
            }
            if questions[stageID]?.isEmpty == false {
                return "Masih ada pertanyaan yang belum dijawab. Lanjutkan tanpa menjawab?"
            }
            return "\(job.stage(stageID)?.name ?? stageID) sudah punya draf. Lanjutkan?"
        case .satisfied(let stageID):
            if job.combinedTests?.passed == false {
                return "Tes gabungan tidak lulus. Periksa hasilnya sebelum menilai \(job.stage(stageID)?.name ?? stageID)."
            }
            return "Tes gabungan selesai. Nilai hasil \(job.stage(stageID)?.name ?? stageID)."
        case .merge:
            return "Semua ticket lulus. Gabung ke branch utama?"
        }
    }

    /// Mengganti agent hanya boleh sebelum tahap mulai, saat gagal, atau menunggu kuota.
    func canChangeAgent(stageID: String) -> Bool {
        switch job.stageStatus[stageID] ?? .notStarted {
        case .notStarted, .failed, .waitingQuota: true
        default: false
        }
    }

    /// Tahap opsional yang sedang menunggu, gagal, atau menunggu kuota: boleh dilewati.
    var optionalStageAwaiting: Stage? {
        guard let stage = job.activeStage, stage.isOptional else { return nil }
        switch job.stageStatus[stage.id] ?? .notStarted {
        case .waitingOwner, .failed, .waitingQuota: return stage
        default: return nil
        }
    }

    /// Ticket terbaru dari mesin, supaya layar rinci selalu membaca status yang hidup.
    func liveTicket(_ id: String) -> Ticket? {
        job.tickets.first { $0.id == id }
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
