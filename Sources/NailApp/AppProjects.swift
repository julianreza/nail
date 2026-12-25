import AppKit
import NailCore

/// Project nyata: folder milik pemilik, agent yang mengerjakannya, dan penyimpanan statusnya.
extension AppModel {
    /// Tempat status pekerjaan disimpan di Mac ini. Memakai id app, karena app lain bisa juga bernama Nail.
    static let storeFolder = URL.applicationSupportDirectory.appending(path: "com.julianreza.nail", directoryHint: .isDirectory)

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
        let folder = folders.first { $0.path == url.path } ?? ProjectFolder(url, taken: projectNames)
        if !folders.contains(folder) {
            folders.append(folder)
            saving { try store?.save(folders) }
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

    /// Membuka lagi project dan pekerjaan yang tersimpan.
    func restore() {
        guard let store else { return }
        let state = store.load()
        folders = state.folders
        for saved in state.jobs {
            guard let path = saved.folder else { continue }
            let folder = URL(filePath: path, directoryHint: .isDirectory)
            let runner = JobRunner(saved: saved, adapters: agentsForFolder(folder), slots: slots, operations: FakeOperations())
            if !folders.contains(where: { $0.path == path }) {
                folders.append(ProjectFolder(name: runner.job.project, path: path))
            }
            insert(runner)
            runner.syncFiles()
        }
        if state.unreadable > 0 {
            toast("\(state.unreadable) file status tidak bisa dibaca dan dibiarkan di tempatnya", symbol: "exclamationmark.triangle")
        }
    }

    /// Pekerjaan nyata tampil sebelum pekerjaan contoh, dan disimpan setiap kali berubah.
    func insert(_ runner: JobRunner) {
        guard runner.job.folder != nil else { return runners.append(runner) }
        runners.insert(runner, at: runners.firstIndex { $0.job.folder == nil } ?? runners.count)
        keepSaved(runner)
    }

    private func keepSaved(_ runner: JobRunner) {
        guard let store, !isQuitting else { return }
        let saved = withObservationTracking { runner.saved } onChange: {
            // Dipanggil sebelum nilainya berubah, jadi disimpan pada giliran berikutnya.
            Task { @MainActor [weak self] in self?.keepSaved(runner) }
        }
        saving { try store.save(saved) }
    }

    /// Kegagalan berulang cukup dikabarkan sekali.
    private func saving(_ save: () throws -> Void) {
        do {
            try save()
            saveFailed = false
        } catch {
            if !saveFailed { toast("Status tidak bisa disimpan: \(error.localizedDescription)", symbol: "exclamationmark.triangle") }
            saveFailed = true
        }
    }

    /// Menyimpan keadaan terakhir, lalu menghentikan proses agent supaya kuotanya tidak terus terpakai.
    func quit() {
        guard !isQuitting else { return }
        let real = runners.filter { $0.job.folder != nil }
        if let store { for runner in real { saving { try store.save(runner.saved) } } }
        isQuitting = true
        real.forEach { $0.stopAll() }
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
