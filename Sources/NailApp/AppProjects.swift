import AppKit
import NailCore
import NailStore

/// Project nyata: folder milik pemilik, agent yang mengerjakannya, dan penyimpanan statusnya.
extension AppModel {
    /// Tempat data Nail disimpan di Mac ini. Memakai id app, karena app lain bisa juga bernama Nail.
    /// Diganti `--data <folder>` untuk pemeriksaan.
    static var storeFolder = URL.applicationSupportDirectory.appending(path: "com.julianreza.nail", directoryHint: .isDirectory)

    /// Membuka database dan memindahkan pekerjaan lama ke dalamnya. `problem` untuk pemilik.
    static func openStore(at folder: URL) -> (store: NailDatabase?, problem: String?) {
        let store: NailDatabase
        do { store = try NailDatabase(directory: folder) } catch { return (nil, unopened(error)) }
        do {
            let result = try store.importLegacy(from: folder)
            return (store, result.flatMap { problem(of: $0) })
        } catch let error as NailDatabase.BackupError {
            return (store, joined(error.localizedDescription, problem(of: error.result, isBackedUp: false)))
        } catch {
            return (store, "Pekerjaan lama belum bisa dipindahkan: \(reason(error)). File lamanya tidak diubah.")
        }
    }

    private static func problem(of result: NailDatabase.ImportResult, isBackedUp: Bool = true) -> String? {
        joined(
            result.unreadable > 0 ? "\(result.unreadable) file pekerjaan lama tidak bisa dibaca dan dibiarkan di tempatnya." : nil,
            result.newer > 0 ? "\(result.newer) pekerjaan punya versi lebih baru dari Nail lama."
                + (isBackedUp ? " Versi itu disimpan di cadangan-json." : "") : nil)
    }

    /// Setiap masalah di barisnya sendiri. Nil kalau tidak ada.
    private static func joined(_ problems: String?...) -> String? {
        let found = problems.compactMap(\.self)
        return found.isEmpty ? nil : found.joined(separator: "\n")
    }

    /// Setelan untuk `--data`. Nil saat Nail dibuka biasa, yang memakai setelan pemilik.
    static var testDefaults: UserDefaults?

    /// Namanya path di dalam foldernya, jadi berkasnya ikut folder itu dan sama setiap kali dibuka.
    static func testDefaults(for folder: URL) -> UserDefaults {
        UserDefaults(suiteName: folder.standardizedFileURL.appending(path: "setelan").path)!
    }

    private static func unopened(_ error: any Error) -> String {
        "Data Nail tidak bisa dibuka: \(reason(error)). Perubahan tidak akan disimpan."
    }

    /// Tanpa titik di akhir, karena kalimatnya masih berlanjut.
    static func reason(_ error: any Error) -> String {
        let text = error.localizedDescription
        return text.hasSuffix(".") ? String(text.dropLast()) : text
    }

    /// Skill di dalam bundel app, atau di repo saat dijalankan dari `.build`.
    nonisolated static let skills = SkillLibrary(directory:
        Bundle.main.url(forResource: "skills", withExtension: nil) ?? URL(filePath: "Resources/skills"))

    /// Claude Code yang terpasang, dan Stitch untuk Desain UI. Dokumennya bukan contoh, jadi Stitch ikut membacanya.
    nonisolated static func folderAgents(_ folder: URL) -> [AgentID: any AgentAdapter] {
        [.claude: ClaudeAdapter(directory: folder, locate: { await ClaudeProgram.shared.locate() }, rules: {
            try? String(contentsOf: folder.appending(path: "docs/ai/RULES.md"), encoding: .utf8)
        }, skill: { skills.text($0) }),
         .stitch: StitchAdapter(client: StitchClient(key: { await StitchKey.read() }), readsDocuments: true) {
             try await DesignLocalizer.localize($0)
         }]
    }

    func folder(named name: String) -> ProjectFolder? { folders.first { $0.name == name } }

    /// Menambah folder sebagai project dan memilihnya. Mengembalikan alasannya kalau ditolak.
    func addFolder(_ url: URL) -> String? {
        if let issue = ProjectFolder.issue(with: url) { return issue }
        if ProjectFolder.isTooWide(url) { return "Folder ini berisi banyak project. Pilih atau buat folder untuk satu project saja." }
        let folder = folders.first { $0.path == url.path } ?? ProjectFolder(url, taken: projectNames)
        if !folders.contains(folder) {
            folders.append(folder)
            keep(.folders)
        }
        newJobProject = folder.name
        return nil
    }

    /// Jendela pilih folder. Nil kalau berhasil atau dibatalkan.
    func pickFolder() -> String? {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "Pilih"
        panel.message = "Pilih folder project. Claude boleh membaca isinya, dan Nail menulis dokumen ke docs/ai/."
        guard panel.runModal() == .OK, let url = panel.url else { return nil }
        return addFolder(url)
    }

    /// Membuka lagi project, pekerjaan, dan alur yang tersimpan. Hanya pekerjaan yang terhenti di tengah
    /// jalan yang ditulis, supaya yang tersimpan tidak terus "sedang berjalan".
    func restore() {
        guard let store else { return }
        let state: NailDatabase.State
        do { state = try store.load() } catch {
            // Yang tidak bisa dibaca tidak boleh ditimpa.
            self.store = nil
            storeProblem = Self.joined(storeProblem, Self.unopened(error))
            return
        }
        folders = state.folders
        if let changes = state.workflows { workflows = changes.library(base: Self.baseWorkflows(settings)) }
        if let changes = state.team { team = changes.library(base: Role.builtIns) }
        if !state.isTeamSaved { staffWorkflows(isStored: state.workflows != nil, in: store) }
        for saved in state.jobs {
            guard let path = saved.folder else { continue }
            let folder = URL(filePath: path, directoryHint: .isDirectory)
            let runner = JobRunner(saved: saved, adapters: agentsForFolder(folder), slots: slots, operations: operations(for: folder))
            if !folders.contains(where: { $0.path == path }) {
                folders.append(ProjectFolder(name: runner.job.project, path: path))
            }
            insert(runner, isSaved: !saved.wasRunning)
            runner.syncFiles()
        }
        continueInterrupted()
        if state.unreadable > 0 {
            storeProblem = Self.joined(storeProblem, "\(state.unreadable) data tersimpan tidak bisa dibaca dan dibiarkan di tempatnya.")
        }
    }

    /// Sekali saja, saat data dari versi tanpa peran pertama dibuka. Yang gagal ditulis dicoba lagi
    /// pada pembukaan berikutnya.
    private func staffWorkflows(isStored: Bool, in store: NailDatabase) {
        workflows = workflows.map { $0.withDefaultRoles() }
        try? store.saveFirstTeam(TeamChanges(library: team, base: Role.builtIns),
                                 workflows: isStored ? WorkflowChanges(library: workflows, base: Self.baseWorkflows(settings)) : nil)
    }

    /// Pekerjaan nyata tampil sebelum pekerjaan contoh, dan disimpan setiap kali berubah.
    /// `isSaved` untuk pekerjaan yang baru dibaca dari database.
    func insert(_ runner: JobRunner, isSaved: Bool = false) {
        guard runner.job.folder != nil else { return runners.append(runner) }
        runners.insert(runner, at: runners.firstIndex { $0.job.folder == nil } ?? runners.count)
        keepSaved(runner, isSaved: isSaved)
    }

    private func keepSaved(_ runner: JobRunner, isSaved: Bool = false) {
        guard store != nil, !isQuitting else { return }
        _ = withObservationTracking { runner.saved } onChange: {
            // Dipanggil sebelum nilainya berubah, jadi disimpan pada giliran berikutnya.
            Task { @MainActor [weak self] in self?.keepSaved(runner) }
        }
        if !isSaved { keep(.job(runner.id)) }
    }

    /// Menyimpan pustaka alur; dipanggil setiap kali `workflows` berubah. Mengembalikan alasannya
    /// kalau tidak tersimpan. Yang gagal dicoba lagi pada penyimpanan berikutnya dan saat app ditutup.
    @discardableResult
    func keepWorkflows() -> String? {
        guard let store else { return storeProblem == nil ? nil : "Data Nail tidak bisa dibuka" }
        do {
            try store.save(WorkflowChanges(library: workflows, base: Self.baseWorkflows(settings)))
            workflowsPending = false
            cloudChanges?.yield(workflows)
            return nil
        } catch {
            workflowsPending = true
            return Self.reason(error)
        }
    }

    /// Untuk tindakan pemilik pada alur: kegagalannya selalu dikabarkan. `what` mis. "Alur Fitur baru".
    @discardableResult
    func keepWorkflows(_ what: String, actionTitle: String? = nil, action: @escaping () -> Void = {}) -> Bool {
        guard let reason = keepWorkflows() else { return true }
        toast("\(what) tidak disimpan. \(reason).", symbol: "exclamationmark.triangle", actionTitle: actionTitle, action: action)
        return false
    }

    /// Untuk pekerjaan dan project, yang tersimpan sendiri. Yang gagal dicoba lagi setelah penyimpanan
    /// berikutnya berhasil dan saat app ditutup; dikabarkan sekali sampai semuanya tersimpan.
    private func keep(_ item: Unsaved) {
        do { try write(item) } catch {
            if unsaved.isEmpty { toast("Status tidak bisa disimpan: \(error.localizedDescription)", symbol: "exclamationmark.triangle") }
            unsaved.insert(item)
            return
        }
        unsaved.remove(item)
        retryUnsaved()
    }

    /// Mencoba setiap yang tertunda satu kali.
    private func retryUnsaved() {
        for item in unsaved where (try? write(item)) != nil { unsaved.remove(item) }
        if workflowsPending { keepWorkflows() }
        if teamPending { keepTeam() }
    }

    /// Menulis isi yang terbaru. Pekerjaan yang sudah tidak ada di daftar tidak ditulis.
    private func write(_ item: Unsaved) throws {
        guard let store else { return }
        switch item {
        case .folders: try store.save(folders)
        case .job(let id):
            if let runner = runners.first(where: { $0.id == id }) { try store.save(runner.saved) }
        }
        cloudChanges?.yield(nil)
    }

    /// Menyimpan keadaan terakhir, lalu menghentikan proses agent supaya kuotanya tidak terus terpakai.
    /// Unggahan tidak ditunggu; sisanya dikirim saat Nail dibuka lagi.
    func quit() {
        guard !isQuitting else { return }
        let real = runners.filter { $0.job.folder != nil }
        unsaved.formUnion(real.map { .job($0.id) })
        retryUnsaved()
        isQuitting = true
        real.forEach { $0.stopAll() }
        trialWork.values.forEach { $0.cancel() }
    }

    func syncFiles() { runners.forEach { $0.syncFiles() } }

    func revealDocuments(of runner: JobRunner) {
        guard let project = runner.job.folder, let folder = runner.files.folder else { return }
        NSWorkspace.shared.open(URL(filePath: project).appending(path: folder))
    }
}

/// Mengingat lokasi `claude`, karena mencarinya lewat shell bisa makan waktu.
actor ClaudeProgram {
    static let shared = ClaudeProgram()
    private var found: URL?

    func locate() async -> URL? {
        if let found, FileManager.default.isExecutableFile(atPath: found.path) { return found }
        found = await ClaudeAdapter.locate()
        return found
    }
}
