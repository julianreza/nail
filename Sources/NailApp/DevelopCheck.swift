import Foundation
import NailCore
import NailStore

/// Develop dari rencana ticket sampai Gabung, di project git sungguhan yang sementara. Agentnya contoh, jadi tanpa kuota.
extension ProjectCheck {
    static func develop(_ check: (String, Bool) -> Void) async {
        let root = FileManager.default.temporaryDirectory.appending(path: "nail-develop-\(UUID().uuidString)").resolvingSymlinksInPath()
        defer { try? FileManager.default.removeItem(at: root) }
        func folder(_ name: String, _ files: [String: String] = [:]) -> URL {
            let folder = root.appending(path: name, directoryHint: .isDirectory)
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            for (path, text) in files { try? Data(text.utf8).write(to: folder.appending(path: path)) }
            return folder
        }
        func exists(_ path: String, in folder: URL) -> Bool { FileManager.default.fileExists(atPath: folder.appending(path: path).path) }
        func until(_ seconds: Int = 60, _ isTrue: () -> Bool) async -> Bool {
            for _ in 0..<seconds * 50 {
                if isTrue() { return true }
                try? await Task.sleep(for: .milliseconds(20))
            }
            return false
        }
        let state = root.appending(path: "status")
        func open() -> AppModel {
            AppModel.demo(speed: 0, store: AppModel.openStore(at: state).store) { _ in workers }
        }

        // Pemilik melihat isi commit pertama sebelum git dibuat.
        let toko = folder("toko", ["isi.txt": "awal\n"]), model = open()
        check("project uji ditambahkan", model.addFolder(toko) == nil)
        let runner = model.startJob(project: model.newJobProject, title: "Kasir", request: "Catat penjualan", workflow: Workflow.builtIns[0])
        await drive(runner, model)
        var started = await model.begin(runner)
        if case .needsGit(let files) = model.setups[runner.id] {
            check("project tanpa git menampilkan isi commit pertama", !started && files.contains("isi.txt"))
        } else {
            check("project tanpa git menampilkan isi commit pertama", false)
        }
        check("git belum dibuat sebelum disetujui", !exists(".git", in: toko) && runner.job.isPlanSaved)
        await model.prepareGit(for: runner)
        var asksProfile = false
        if case .needsProfile = model.setups[runner.id] { asksProfile = true }
        check("setelah git siap, Nail menanyakan cara menjalankan project", exists(".git", in: toko) && asksProfile)

        await model.tryProfile(ProjectProfile(test: "echo rusak; exit 1"), for: runner)
        check("tes yang sudah gagal sebelum ada perubahan diberitahukan",
              model.trials[toko.path] == .done(passed: false, message: "Tes project ini sudah gagal sebelum ada perubahan.", output: "rusak\n"))
        await model.saveProfile(ProjectProfile(test: "echo lulus; test -f isi.txt", run: "echo halo; sleep 60"), for: runner)
        check("Siapkan project tersimpan", model.hasProfile(runner) && model.setups[runner.id] == .ready(warning: nil))

        // Perubahan pemilik hanya diperingatkan.
        try? Data("milik pemilik".utf8).write(to: toko.appending(path: "catatan.txt"))
        let readiness = await model.readiness(of: runner)
        check("perubahan pemilik diperingatkan tanpa menghalangi", readiness.isReady && readiness != .ready(warning: nil))

        model.claudeCheck = { .claudeChanged("9.9") }
        started = await model.begin(runner)
        check("versi Claude yang belum dikenali tidak memulai ticket", !started && runner.job.isPlanSaved && runner.job.git == nil)
        model.claudeCheck = { nil }

        started = await model.begin(runner)
        check("Setujui dan mulai menjalankan ticket", started && !runner.job.isPlanSaved)
        check("pekerjaan yang ticketnya sudah dimulai tidak bisa dipindah", model.moveJob(runner, to: folder("lain")) != nil)
        // T03 dan T01 tidak saling menunggu, jadi berjalan bersamaan.
        let asked = await until { runner.permissions.contains { $0.ask == .site("pub.dev") } }
        check("izin situs sampai ke pemilik", asked && model.attention.contains { $0.jobID == runner.id })
        if let permission = runner.permissions.first { model.answer(permission, on: runner, .always) }
        let tryOut = runner.job.workflow.stages.first { $0.kind == .tryOut }?.id ?? ""
        let finished = await until(20) { runner.job.stageStatus[tryOut] == .waitingOwner }
        check("semua ticket selesai sampai Coba", finished && runner.job.tickets.allSatisfy { $0.status == .merged })
        check("situs yang diizinkan untuk project ikut tersimpan",
              (try? model.store?.profile(for: toko.path))??.sites == ["pub.dev"])
        check("Nail menjalankan tesnya sendiri", runner.job.tickets.allSatisfy { $0.tests?.passed == true && $0.tests?.output.contains("lulus") == true })
        check("folder project belum berubah sebelum Gabung", !exists("T01.js", in: toko))
        if let git = runner.job.tickets.first?.git {
            let text = await model.readDiff(toko, git, "T01.js")
            check("perubahan ticket masih terbaca setelah digabung", text.map(DiffText.init)?.added == 1)
        } else {
            check("perubahan ticket masih terbaca setelah digabung", false)
        }

        // Coba, lalu Gabung.
        let problem = await runner.launch()
        let isRunning = await until(10) { runner.launchLines.contains("halo") }
        check("Jalankan app menampilkan keluarannya", problem == nil && isRunning && runner.launched != nil)
        model.decide(.satisfied(stageID: tryOut), on: runner)
        check("app berhenti setelah Puas", runner.launched == nil)
        for _ in 0..<5 where runner.job.phase == .active {
            await runner.waitUntilIdle()
            if let prompt = runner.job.stagePrompt { runner.send(.skipped(stageID: prompt.stageID)) }
            else if let decision = runner.ownerDecision { model.decide(decision, on: runner) }
        }
        check("Gabung menunggu pemilik", runner.job.phase == .readyToMerge && !exists("T01.js", in: toko))
        model.decide(.merge, on: runner)
        _ = await until(20) { runner.job.phase != .merging }
        check("Gabung ditolak selama ada perubahan pemilik", runner.job.phase == .readyToMerge
              && runner.job.mergeProblem?.contains("catatan.txt") == true && !exists("T01.js", in: toko)
              && (try? String(contentsOf: toko.appending(path: "catatan.txt"), encoding: .utf8)) == "milik pemilik")
        try? FileManager.default.moveItem(at: toko.appending(path: "catatan.txt"), to: root.appending(path: "catatan.txt"))
        model.decide(.merge, on: runner)
        _ = await until(20) { runner.job.phase != .merging }
        check("Coba lagi membawa hasilnya ke folder project",
              runner.job.phase == .merged && ["T01.js", "T02.js", "T03.js", "T04.js"].allSatisfy { exists($0, in: toko) })

        // Folder yang tidak bisa dipakai. Pekerjaan di Documents hanya diperiksa, tidak pernah ditulis.
        func small(_ url: URL) -> JobRunner {
            JobRunner(job: Job(project: url.lastPathComponent, title: "Kecil", request: "x", workflow: Workflow.builtIns[2], folder: url.path),
                      adapters: [:], slots: AgentSlots(), operations: FakeOperations())
        }
        let wide = await model.readiness(of: small(FileManager.default.homeDirectoryForCurrentUser.appending(path: "Documents")))
        check("folder Documents terlalu luas untuk satu project", wide == .folderTooWide)
        let nested = await model.readiness(of: small(folder("toko/dalam")))
        check("folder di dalam repo lain ditolak", nested == .folderIssue(.notTheRoot))
        let broken = await model.readiness(of: small(folder("rusak", [".git": "bukan git"])))
        var isBlocked = false
        if case .blocked = broken { isBlocked = true }
        check("git yang rusak tidak ditawari Siapkan git", isBlocked)

        let old = folder("lama", ["a.txt": "a"]), new = folder("pindahan")
        _ = model.addFolder(old)
        let moving = model.startJob(project: model.newJobProject, title: "Pindah", request: "x", workflow: Workflow.builtIns[0])
        await drive(moving, model)
        let spec = "docs/ai/pindah/03-spec.md", before = try? Data(contentsOf: old.appending(path: spec))
        let refused = model.moveJob(moving, to: new)
        let now = model.runners.first { $0.id == moving.id }
        check("pekerjaan pindah folder beserta dokumennya", refused == nil && before != nil && now?.job.folder == new.path
              && (try? Data(contentsOf: new.appending(path: spec))) == before && (try? Data(contentsOf: old.appending(path: spec))) == before)

        // Jadwal tidak bisa bertanya.
        let plain = folder("polos", ["a.txt": "a"])
        _ = model.addFolder(plain)
        model.prepareSchedule(project: model.newJobProject, title: "Malam", request: "x", workflow: Workflow.builtIns[2])
        if let night = model.runners.first(where: { $0.job.title == "Malam" }) {
            model.toasts = []
            model.beginScheduled(night)
            let told = await until(10) { !model.toasts.isEmpty }
            check("jadwal yang belum siap dikabarkan dan tidak dimulai", told && !night.job.hasStarted && !exists(".git", in: plain))
        } else {
            check("jadwal yang belum siap dikabarkan dan tidak dimulai", false)
        }
        model.quit()

        // Nail mati tanpa sempat menghentikan prosesnya.
        let left = ManagedProcess(URL(filePath: "/bin/sleep"), ["300"], in: root, environment: [:])
        if let mark = try? left.start(onLine: { _ in }) {
            try? model.store?.remember(mark)
            let again = open()
            let isGone = await until(10) { kill(mark.pid, 0) != 0 }
            check("proses yang tertinggal dihentikan saat Nail dibuka", isGone && (try? again.store?.processes())?.isEmpty == true)
            left.stop()
            again.quit()
        } else {
            check("proses yang tertinggal dihentikan saat Nail dibuka", false)
        }
    }

    /// Rencananya dari agent contoh, tetapi ticketnya benar-benar menulis file di worktree.
    private static var workers: [AgentID: any AgentAdapter] {
        let plan = DemoData.script(speed: 0)
        return [.claude: FakeAdapter { request in
            guard let place = request.workplace, let ticket = request.ticket else { return plan(request) }
            guard request.stage.kind == .work else { return plan(request) }
            let file = place.limits.worktree.appending(path: "\(ticket.id).js")
            let old = (try? String(contentsOf: file, encoding: .utf8)) ?? ""
            try? Data((old + "kerja\n").utf8).write(to: file)
            let done = FakeStep(event: .finished(.work(changedFiles: [])))
            return ticket.id == "T03" ? [.init(event: .permission(id: UUID(), .site("pub.dev"))), done] : [done]
        }]
    }
}
