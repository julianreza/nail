import AppKit
import CryptoKit
import NailCore
import NailStore

/// Apakah ticket pertama sebuah pekerjaan sudah bisa dimulai, dan apa yang kurang kalau belum.
enum Readiness: Equatable {
    case ready(warning: String?)
    /// Isi commit pertama yang akan dibuat.
    case needsGit([String])
    case folderIssue(GitIssue)
    case folderTooWide
    case needsProfile(ProjectProfile)
    /// Versi Claude Code yang belum dikenali.
    case claudeChanged(String)
    case blocked(String)

    var isReady: Bool { if case .ready = self { true } else { false } }
}

/// Hasil "Coba dulu".
enum ProfileTrial: Equatable {
    case running
    case done(passed: Bool, message: String, output: String)
}

/// Dari rencana ticket ke agent yang bekerja di project nyata.
extension AppModel {
    /// Tanpa database tidak ada tempat mencatat proses dan worktree, jadi ticket tidak bisa dikerjakan.
    func operations(for folder: URL?) -> any JobOperations {
        guard let folder, let work = projectWork(folder) else { return FakeOperations() }
        return work
    }

    private func projectWork(_ folder: URL) -> ProjectOperations? {
        guard let store else { return nil }
        let path = folder.path(percentEncoded: false).droppingLastSlash
        let id = SHA256.hash(data: Data(path.utf8)).prefix(8).map { String(format: "%02x", $0) }.joined()
        return ProjectOperations(
            root: URL(filePath: path, directoryHint: .isDirectory),
            worktrees: store.directory.appending(path: "worktrees"),
            // Terpisah per project, supaya satu project tidak bisa menitipkan sesuatu ke project lain.
            cache: store.directory.appending(path: "cache/\(id)"),
            profile: { (try? store.profile(for: path)) ?? ProjectProfile() },
            saveProfile: { try? store.save($0, for: path) },
            remember: { mark, isRunning in
                if isRunning { try? store.remember(mark) } else { try? store.forget(mark) }
            })
    }

    /// Setelah dibuka lagi: proses yang tertinggal dihentikan dulu, baru penggabungan yang terputus diteruskan.
    func continueInterrupted() {
        guard let store else { return }
        for mark in (try? store.processes()) ?? [] {
            ManagedProcess.stopLeftover(mark)
            try? store.forget(mark)
        }
        for folder in folders {
            guard let work = projectWork(folder.url) else { continue }
            Task { await work.removeTrials() }
        }
        for runner in runners where runner.job.git != nil && [.active, .merging].contains(runner.job.phase) {
            Task { await runner.recover() }
        }
    }

    // MARK: - Memulai

    /// Memulai pekerjaan. Alur yang langsung masuk Kerja diperiksa dulu seperti rencana ticket.
    func start(_ runner: JobRunner) {
        guard runner.job.startsWithTickets else { return runner.send(.start) }
        Task { await begin(runner) }
    }

    /// Memulai ticket pertama kalau semuanya siap. Kalau belum, `setups` berisi yang harus diselesaikan pemilik.
    @discardableResult
    func begin(_ runner: JobRunner) async -> Bool {
        guard starting.insert(runner.id).inserted else { return false }
        defer { starting.remove(runner.id) }
        var readiness = await readiness(of: runner)
        if readiness.isReady, let problem = await claudeCheck() { readiness = problem }
        // Pekerjaannya bisa sudah dipindahkan atau dihapus selama diperiksa.
        guard !isQuitting, runners.contains(where: { $0 === runner }) else { return false }
        setups[runner.id] = readiness
        guard readiness.isReady else { return false }
        if !runner.job.hasStarted {
            runner.send(.start)
        } else if let stage = runner.job.workflow.stages.first(where: { $0.kind == .ticketSplit }) {
            runner.send(.approved(stageID: stage.id))
        }
        return true
    }

    /// Jadwal tidak bisa bertanya, jadi pekerjaan yang belum siap dikabarkan dan tidak dimulai.
    func beginScheduled(_ runner: JobRunner) {
        Task {
            let didStart = await begin(runner)
            toast(didStart ? "\(runner.job.title) dimulai sesuai jadwal" : "\(runner.job.title) belum bisa dimulai. Projectnya perlu disiapkan dulu.",
                  symbol: didStart ? "play.fill" : "exclamationmark.triangle", actionTitle: "Buka") {
                self.select(.job(runner.id))
            }
        }
    }

    /// Hanya membaca; folder project tidak diubah.
    func readiness(of runner: JobRunner) async -> Readiness {
        guard let path = runner.job.folder else { return .ready(warning: nil) }
        let root = URL(filePath: path, directoryHint: .isDirectory)
        guard !ProjectFolder.isTooWide(root) else { return .folderTooWide }
        guard let store else { return .blocked("Data Nail tidak bisa dibuka, jadi ticket belum bisa dikerjakan.") }
        guard FileManager.default.fileExists(atPath: path) else {
            return .blocked("Folder \(root.lastPathComponent) tidak ditemukan. Kembalikan foldernya, atau pindahkan pekerjaan ini ke folder lain.")
        }
        switch await GitRepository.issue(at: root) {
        case .notARepository, .noCommit:
            guard let files = try? await GitRepository.filesForFirstCommit(at: root) else {
                return .blocked("Folder .git di project ini tidak bisa dibaca. Perbaiki dulu lewat Terminal, lalu periksa lagi.")
            }
            return files.contains { $0.hasSuffix("/") } ? .folderIssue(.hasSubmodules) : .needsGit(files)
        case let issue?: return .folderIssue(issue)
        case nil: break
        }
        do {
            guard try store.profile(for: path) != nil else { return .needsProfile(.guess(at: root)) }
        } catch {
            return .blocked("Isi Siapkan project tidak bisa dibaca: \(error.localizedDescription)")
        }
        let count = (try? await GitRepository(root: root).uncommitted(at: root).count) ?? 0
        return .ready(warning: count == 0 ? nil : "Ada \(count) file yang belum di-commit di folder project. Perubahannya tidak ikut dikerjakan agent.")
    }

    /// Memperbarui kartu tanpa memulai apa pun. Dilewati di foto layar, yang tidak memiliki database.
    func refreshSetup(of runner: JobRunner) async {
        guard store != nil, !starting.contains(runner.id) else { return }
        let readiness = await readiness(of: runner)
        guard runners.contains(where: { $0 === runner }) else { return }
        // Isian yang sedang diubah pemilik tidak ditimpa tebakan.
        if case .needsProfile = readiness, case .needsProfile = setups[runner.id] { return }
        setups[runner.id] = readiness
    }

    // MARK: - Siapkan project

    /// Tombol "Siapkan git", setelah pemilik melihat daftar filenya.
    func prepareGit(for runner: JobRunner) async {
        guard let path = runner.job.folder else { return }
        do {
            try await GitRepository.prepare(at: URL(filePath: path, directoryHint: .isDirectory))
        } catch {
            toast((error as? GitIssue)?.message ?? "Git tidak bisa disiapkan di folder ini.", symbol: "exclamationmark.triangle")
        }
        await refreshSetup(of: runner)
    }

    /// Membuka lagi kartunya untuk project yang sudah disiapkan.
    func editProfile(of runner: JobRunner) {
        guard let path = runner.job.folder else { return }
        let saved = (try? store?.profile(for: path)) ?? nil
        trials[path] = nil
        setups[runner.id] = .needsProfile(saved ?? .guess(at: URL(filePath: path)))
    }

    func hasProfile(_ runner: JobRunner) -> Bool {
        runner.job.folder.flatMap { path in (try? store?.profile(for: path)) ?? nil } != nil
    }

    func closeSetup(of runner: JobRunner) { setups[runner.id] = nil }

    func saveProfile(_ profile: ProjectProfile, for runner: JobRunner) async {
        guard let store, let path = runner.job.folder else { return }
        do {
            try store.save(profile, for: path)
        } catch {
            return toast("Siapkan project tidak tersimpan: \(error.localizedDescription)", symbol: "exclamationmark.triangle")
        }
        trials[path] = nil
        // Pekerjaan lain di project yang sama memakai isian yang sama.
        for other in runners where other.job.folder == path { setups[other.id] = nil }
        await refreshSetup(of: runner)
    }

    /// "Coba dulu": memasang dan menjalankan tes di folder sementara.
    func tryProfile(_ profile: ProjectProfile, for runner: JobRunner) async {
        guard let path = runner.job.folder, trials[path] != .running, trialWork[path] == nil,
              let work = projectWork(URL(filePath: path, directoryHint: .isDirectory)) else { return }
        trials[path] = .running
        let task = Task { await work.tryProfile(profile) }
        trialWork[path] = task
        let (setup, tests) = await task.value
        trialWork[path] = nil
        // Pemilik bisa sudah menyimpan tanpa menunggu hasilnya.
        guard trials[path] == .running else { return }
        trials[path] = if let setup, !setup.passed {
            .done(passed: false, message: "Perintah pasang gagal.", output: setup.output)
        } else if let tests, !tests.passed {
            .done(passed: false, message: "Tes project ini sudah gagal sebelum ada perubahan.", output: tests.output)
        } else if tests != nil {
            .done(passed: true, message: "Semua berhasil, termasuk tesnya.", output: "")
        } else {
            .done(passed: true, message: "Tidak ada masalah. Perintah tes masih kosong, jadi hasil ticket tidak dites otomatis.", output: "")
        }
    }

    // MARK: - Pindah folder

    /// Memindahkan pekerjaan yang ticketnya belum dimulai. Dokumennya disalin, dan yang lama dibiarkan. Alasannya kalau ditolak.
    func moveJob(_ runner: JobRunner, to url: URL) -> String? {
        guard runner.job.canMove, runner.thinking.isEmpty, !starting.contains(runner.id) else {
            return "Pekerjaan yang sedang berjalan atau ticketnya sudah dimulai tidak bisa dipindahkan."
        }
        guard runner.conflicts.isEmpty else { return "Pilih dulu isi dokumen yang berubah di luar Nail." }
        guard url.path != runner.job.folder else { return "Pekerjaan ini sudah berada di folder itu." }
        guard let index = runners.firstIndex(where: { $0 === runner }) else { return nil }
        if let problem = addFolder(url) { return problem }
        guard let folder = folders.first(where: { $0.path == url.path }) else { return nil }
        let moved = JobRunner(saved: runner.saved.moved(to: folder), adapters: agentsForFolder(folder.url), slots: slots,
                              operations: operations(for: folder.url))
        setups[runner.id] = nil
        runners.remove(at: index)
        insert(moved)
        moved.syncFiles()
        toast("Dipindahkan ke \(folder.name). Dokumen lama tetap ada di folder sebelumnya.")
        Task { await refreshSetup(of: moved) }
        return nil
    }

    /// Jendela pilih folder untuk memindahkan pekerjaan. Nil kalau berhasil atau dibatalkan.
    func pickMove(_ runner: JobRunner) -> String? {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "Pindahkan"
        panel.message = "Pilih atau buat folder untuk satu project. Dokumen pekerjaan ini disalin ke sana."
        guard panel.runModal() == .OK, let url = panel.url else { return nil }
        return moveJob(runner, to: url)
    }

    // MARK: - Claude

    /// Uji kecil sekali per versi Claude Code. Nil kalau bisa dipakai.
    func checkClaude(remembering defaults: UserDefaults) async -> Readiness? {
        guard let store else { return nil }
        let key = "claudeDikenali", folder = store.directory.appending(path: "uji-claude")
        let adapter = ClaudeAdapter(directory: folder, locate: { await ClaudeProgram.shared.locate() })
        let health = await adapter.health()
        guard health.installed else { return .blocked(AgentFailure.notInstalled.message(agent: .claude)) }
        guard health.loggedIn else { return .blocked(AgentFailure.notLoggedIn.message(agent: .claude)) }
        let version = health.version ?? "?"
        guard defaults.string(forKey: key) != version else { return nil }
        // Hanya sisa uji sebelumnya yang pernah ada di sini.
        try? FileManager.default.removeItem(at: folder)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        switch await ClaudeProbe.check(adapter, in: folder) {
        case .known:
            defaults.set(version, forKey: key)
            return nil
        case .unknown: return .claudeChanged(version)
        case .failed(let reason): return .blocked(reason)
        }
    }

    // MARK: - Perubahan

    static func diff(in root: URL, _ git: TicketGit, _ path: String) async -> String? {
        try? await GitRepository(root: root).diff(from: git.base, to: git.head ?? git.branch, path: path)
    }
}

extension Job {
    /// Alur di project nyata yang tidak memiliki tahap rencana.
    var startsWithTickets: Bool { folder != nil && !hasStarted && workflow.stages.first?.kind.isPerTicket == true }

    var quotaTickets: Int { tickets.count { if case .waitingQuota = $0.status { true } else { false } } }

    /// File yang berubah di semua ticket yang digabung.
    var changedFiles: Int { Set(tickets.filter { $0.status == .merged }.flatMap { ($0.changes ?? []).map(\.path) }).count }
}

private extension String {
    var droppingLastSlash: String { count > 1 && hasSuffix("/") ? String(dropLast()) : self }
}
