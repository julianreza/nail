import Foundation
import NailCore
import NailStore
import SQLite3

/// Pemeriksaan project nyata lewat tindakan yang sama dengan tombol di app. Statusnya
/// disimpan di folder sementara, bukan di penyimpanan pemilik.
@MainActor
enum ProjectCheck {
    /// Dengan agent contoh, tanpa kuota.
    static func offline(_ check: (String, Bool) -> Void) async {
        let root = FileManager.default.temporaryDirectory.appending(path: "nail-periksa-\(UUID().uuidString)")
        let project = root.appending(path: "nail")
        try? FileManager.default.createDirectory(at: project, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let state = root.appending(path: "status")
        func open() -> AppModel {
            AppModel.demo(speed: 0, store: AppModel.openStore(at: state).store) { _ in DemoData.adapters(speed: 0) }
        }

        let model = open()
        let demoJobs = model.runners.count
        check("skill lima tahap depan ikut terpasang",
              ["brainstorm", "grill", "spec", "desain-ui", "ticket"].allSatisfy { AppModel.skills.text($0) != nil })
        check("folder rumah ditolak", model.addFolder(FileManager.default.homeDirectoryForCurrentUser) != nil && model.folders.isEmpty)
        check("folder bernama sama dengan project contoh dibedakan",
              model.addFolder(project) == nil && model.newJobProject == "nail (\(root.lastPathComponent))")
        check("memilih folder yang sama tidak menggandakannya", model.addFolder(project) == nil && model.folders.count == 1)
        check("folder project belum disentuh", (try? FileManager.default.contentsOfDirectory(atPath: project.path))?.isEmpty == true)

        let waiting = model.attention.count
        let runner = model.startJob(project: model.newJobProject, title: "Kasir", request: "Catat penjualan", workflow: Workflow.builtIns[0],
                                    theme: DesignTheme(backdrop: .dark))
        await drive(runner, model)
        check("pekerjaan nyata berhenti di rencana ticket", runner.job.isPlanSaved && runner.ownerDecision == nil)
        check("rencana tersimpan tidak dihitung Butuh Anda", !model.attention.contains { $0.jobID == runner.id } && waiting > 0)
        let folder = project.appending(path: "docs/ai/kasir")
        check("tema yang dipilih di awal langsung dipakai desainnya",
              runner.job.theme?.backdrop == .dark && runner.job.documents[Stage.designID]?.contains("`--latar`: #17191C") == true)
        let written = (FileManager.default.enumerator(atPath: folder.path)?.allObjects as? [String] ?? []).filter { $0.hasSuffix(".md") }
        check("dokumen dan ticket ada di docs/ai", written.count == 4 + runner.job.tickets.count)

        try? await Task.sleep(for: .milliseconds(100))
        let file = state.appending(path: "nail.sqlite")
        let before = try? Data(contentsOf: file)
        let again = open()
        try? await Task.sleep(for: .milliseconds(100))
        check("membuka app tidak menulis apa pun", before != nil && (try? Data(contentsOf: file)) == before)
        check("project dan pekerjaan kembali setelah app dibuka lagi",
              again.folders == model.folders && again.runners.count == demoJobs + 1
              && again.runners.first?.job.isPlanSaved == true && again.runners.first?.conflicts.isEmpty == true)
        try? Data("Spec dari editor".utf8).write(to: folder.appending(path: "03-spec.md"))
        again.syncFiles()
        check("file yang diubah di luar Nail ditanyakan", again.runners.first?.conflicts.first?.stageID == "spec")
        model.quit()
        again.quit()
    }

    /// Alur yang tersimpan, dan penyimpanan yang bermasalah.
    static func storage(_ check: (String, Bool) -> Void) async {
        let files = FileManager.default
        let root = files.temporaryDirectory.appending(path: "nail-periksa-\(UUID().uuidString)")
        defer { try? files.removeItem(at: root) }
        func folder(_ name: String) -> URL {
            let folder = root.appending(path: name)
            try? files.createDirectory(at: folder, withIntermediateDirectories: true)
            return folder
        }
        func open(_ folder: URL, defaults: UserDefaults? = nil) -> AppModel {
            let opened = AppModel.openStore(at: folder)
            return AppModel.demo(speed: 0, defaults: defaults, store: opened.store, storeProblem: opened.problem)
        }
        func sql(_ statements: String, in folder: URL) {
            var handle: OpaquePointer?
            sqlite3_open(folder.appending(path: "nail.sqlite").path, &handle)
            sqlite3_exec(handle, statements, nil, nil, nil)
            sqlite3_close(handle)
        }
        func changes(_ folder: URL) -> WorkflowChanges? { try? NailDatabase(directory: folder).load().workflows }

        let edited = folder("alur"), model = open(edited)
        check("alur bawaan tampil tanpa ditulis", model.workflows == Workflow.builtIns && changes(edited) == nil)
        var first = model.workflows[0]
        first.name = "Fitur toko"
        model.saveWorkflow(first)
        check("alur yang diubah tetap ada", open(edited).workflows == [first] + Workflow.builtIns.dropFirst())
        model.deleteWorkflow(Workflow.builtIns[1].id)
        let undo = model.toasts.last
        check("alur yang dihapus tetap hilang",
              open(edited).workflows.map(\.id) == Workflow.builtIns.map(\.id).filter { $0 != Workflow.builtIns[1].id })
        undo?.action()
        check("Urungkan mengembalikannya", open(edited).workflows == [first] + Workflow.builtIns.dropFirst())
        for workflow in model.workflows { model.deleteWorkflow(workflow.id) }
        let emptied = open(edited)
        check("semua alur dihapus tetap kosong", emptied.workflows.isEmpty && changes(edited)?.deleted.count == Workflow.builtIns.count)

        // Nama berupa path: berkasnya jatuh di folder sementara, bukan di ~/Library/Preferences.
        let stitched = folder("stitch"), suite = root.appending(path: "setelan").path
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let designer = open(stitched, defaults: defaults)
        designer.setUsesStitch(true)
        check("ganti Stitch tidak dihitung sebagai alur yang diubah", changes(stitched)?.changed.isEmpty == true)
        check("alur Stitch kembali setelah dibuka lagi",
              open(stitched, defaults: defaults).workflows == Workflow.builtIns.map { $0.designed(by: .stitch) })
        for workflow in designer.workflows { designer.deleteWorkflow(workflow.id) }
        designer.restoreWorkflows()
        check("Pulihkan alur bawaan mengikuti Stitch dan tidak dihitung sebagai perubahan",
              designer.workflows == Workflow.builtIns.map { $0.designed(by: .stitch) }
              && changes(stitched) == WorkflowChanges(library: designer.workflows, base: designer.workflows))

        let broken = folder("rusak"), damaged = Data(String(repeating: "bukan database ", count: 100).utf8)
        try? damaged.write(to: broken.appending(path: "nail.sqlite"))
        let failed = AppModel.openStore(at: broken)
        check("database rusak tidak membuat app gagal", failed.store == nil && failed.problem != nil
              && (try? Data(contentsOf: broken.appending(path: "nail.sqlite"))) == damaged)

        // Bisa dibuka, tetapi isinya tidak bisa dibaca.
        let unread = folder("tak-terbaca"), file = unread.appending(path: "nail.sqlite")
        _ = AppModel.openStore(at: unread)
        sql("DROP TABLE workflowChanges", in: unread)
        let before = try? Data(contentsOf: file)
        let blind = open(unread)
        _ = blind.addFolder(folder("project"))
        blind.saveWorkflow(first)
        check("data yang gagal dimuat dikabarkan dan tidak ditulisi",
              blind.storeProblem?.hasPrefix("Data Nail tidak bisa dibuka: ") == true
              && before != nil && (try? Data(contentsOf: file)) == before)

        // Tanpa database, tidak satu pun tindakan alur boleh terdengar berhasil.
        let closed = "tidak disimpan. Data Nail tidak bisa dibuka."
        func latest(_ model: AppModel, _ act: () -> Void) -> [String] {
            model.toasts = []
            act()
            return model.toasts.map(\.text)
        }
        check("simpan alur tanpa database dikabarkan tidak disimpan",
              latest(blind) { blind.saveWorkflow(first) } == ["Alur Fitur toko \(closed)"])
        check("hapus alur tanpa database dikabarkan tidak disimpan",
              latest(blind) { blind.deleteWorkflow(first.id) } == ["Penghapusan alur Fitur toko \(closed)"])
        let bringBack = blind.toasts.last
        check("Urungkan tanpa database dikabarkan tidak disimpan",
              bringBack?.actionTitle == "Urungkan"
              && latest(blind) { bringBack?.action() } == ["Pengembalian alur Fitur toko \(closed)"]
              && blind.workflows.first == first)
        check("pulihkan alur tanpa database dikabarkan tidak disimpan",
              latest(blind) { blind.restoreWorkflows() } == ["Pemulihan alur bawaan \(closed)"])
        check("ganti Stitch tanpa database dikabarkan tidak disimpan",
              latest(blind) { blind.setUsesStitch(true) } == ["Perubahan Stitch pada alur \(closed)"])
        let sample = AppModel.demo(speed: 0)
        check("app contoh tetap memakai kabar biasa", latest(sample) { sample.saveWorkflow(first) } == ["Alur Fitur toko disimpan"])

        // Database menolak ditulisi, lalu pulih.
        let block = """
            CREATE TRIGGER tolakAlur BEFORE INSERT ON workflowChanges BEGIN SELECT RAISE(ABORT, 'ditolak'); END;
            CREATE TRIGGER tolakKerja BEFORE INSERT ON job BEGIN SELECT RAISE(ABORT, 'ditolak'); END;
            """
        let unblock = "DROP TRIGGER tolakAlur; DROP TRIGGER tolakKerja;"
        let refusing = folder("menolak"), refused = open(refusing)
        _ = refused.addFolder(folder("toko"))
        sql(block, in: refusing)
        let jobTexts = latest(refused) {
            for title in ["Satu", "Dua"] {
                refused.prepareSchedule(project: refused.newJobProject, title: title, request: title, workflow: Workflow.builtIns[0])
            }
        }
        check("kegagalan simpan pekerjaan yang berulang dikabarkan sekali",
              jobTexts.count == 1 && jobTexts[0].hasPrefix("Status tidak bisa disimpan: "))
        for _ in 1...2 {
            let texts = latest(refused) { refused.saveWorkflow(first) }
            check("alur yang gagal disimpan selalu dikabarkan",
                  texts.count == 1 && texts[0].hasPrefix("Alur Fitur toko tidak disimpan. ") && changes(refusing) == nil)
        }
        sql(unblock, in: refusing)
        _ = refused.addFolder(folder("gudang"))
        check("alur yang tertunda ikut tersimpan pada penyimpanan berikutnya", changes(refusing)?.changed == [first])
        sql("DELETE FROM workflowChanges", in: refusing)
        refused.quit()
        check("menutup app tanpa alur tertunda tidak menulis alur", changes(refusing) == nil)

        let late = folder("tertunda"), pending = open(late)
        sql(block, in: late)
        pending.saveWorkflow(first)
        sql(unblock, in: late)
        check("alur tertunda belum tersimpan sebelum app ditutup", changes(late) == nil)
        pending.quit()
        check("menutup app menyimpan alur yang tertunda", changes(late)?.changed == [first])

        // Setelan app yang dibuka dengan --data.
        let trial = folder("setelan-uji"), other = folder("setelan-lain")
        AppModel.demo(speed: 0, defaults: AppModel.testDefaults(for: trial)).setKeepsAwake(false)
        check("setelan --data bertahan per folder",
              !AppSettings(from: AppModel.testDefaults(for: trial)).keepsAwake
              && AppSettings(from: AppModel.testDefaults(for: other)).keepsAwake)
        AppModel.testDefaults(for: trial).removePersistentDomain(forName: trial.appending(path: "setelan").path)

        let old = folder("json-rusak"), projects = old.appending(path: "projects.json")
        try? Data("rusak".utf8).write(to: projects)
        for _ in 1...2 {
            check("file lama yang rusak dikabarkan setiap dibuka",
                  open(old).storeProblem == "1 file pekerjaan lama tidak bisa dibaca dan dibiarkan di tempatnya.")
        }

        // Datanya sudah masuk, tetapi file lamanya tidak bisa dipindah.
        let stuck = folder("json-tertahan"), kasir = ProjectFolder(name: "kasir", path: "/tidak/ada/kasir")
        try? JSONEncoder().encode([kasir]).write(to: stuck.appending(path: "projects.json"))
        try? Data().write(to: stuck.appending(path: "cadangan-json"))
        let moved = open(stuck)
        check("gagal memindah file lama tetap memakai database",
              moved.store != nil && moved.folders == [kasir]
              && moved.storeProblem == "Pekerjaan lama sudah masuk, tetapi file lamanya belum bisa dipindah ke cadangan.")

        // Nail lama menulis pekerjaan yang sudah ada di database.
        let rival = folder("nail-lama"), jobs = rival.appending(path: "jobs"), current = open(rival)
        _ = current.addFolder(folder("warung"))
        current.prepareSchedule(project: current.newJobProject, title: "Baru", request: "Baru", workflow: Workflow.builtIns[0])
        let twin = current.runners[0]
        current.quit()
        func writeOld(title: String) {
            guard let data = try? JSONEncoder().encode(twin.saved),
                  var object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  var job = object["job"] as? [String: Any] else { return }
            job["title"] = title
            object["job"] = job
            try? files.createDirectory(at: jobs, withIntermediateDirectories: true)
            try? JSONSerialization.data(withJSONObject: object).write(to: jobs.appending(path: "\(twin.id.uuidString).json"))
        }
        let newer = "1 pekerjaan punya versi lebih baru dari Nail lama."
        writeOld(title: "Baru")
        check("versi Nail lama yang isinya sama tidak dikabarkan", open(rival).storeProblem == nil)
        writeOld(title: "Lama")
        let kept = open(rival)
        check("versi lebih baru dari Nail lama dikabarkan dan database tetap dipakai",
              kept.storeProblem == "\(newer) Versi itu disimpan di cadangan-json." && kept.runners[0].job.title == "Baru")
        check("kabar versi lebih baru hanya sekali", open(rival).storeProblem == nil)

        // Beberapa masalah sekaligus.
        let unreadableRow = "1 data tersimpan tidak bisa dibaca dan dibiarkan di tempatnya."
        writeOld(title: "Lama")
        sql("UPDATE job SET body = 'rusak'", in: rival)
        let several = open(rival)
        check("data rusak dan versi lebih baru sama-sama tetap terlihat di dashboard",
              several.storeProblem == "\(newer) Versi itu disimpan di cadangan-json.\n\(unreadableRow)" && several.toasts.isEmpty)
        check("data rusak dikabarkan setiap dibuka", open(rival).storeProblem == unreadableRow)
        writeOld(title: "Lama")
        try? files.removeItem(at: rival.appending(path: "cadangan-json"))
        try? Data().write(to: rival.appending(path: "cadangan-json"))
        try? Data("rusak".utf8).write(to: rival.appending(path: "projects.json"))
        check("versi lebih baru yang belum bisa dipindah tidak disebut sudah di cadangan",
              open(rival).storeProblem == [
                  "Pekerjaan lama sudah masuk, tetapi file lamanya belum bisa dipindah ke cadangan.",
                  "1 file pekerjaan lama tidak bisa dibaca dan dibiarkan di tempatnya.", newer, unreadableRow,
              ].joined(separator: "\n"))
        sql("DROP TABLE workflowChanges", in: rival)
        let unloaded = open(rival)
        check("kabar pemindahan tetap ada saat data gagal dimuat",
              unloaded.store == nil && unloaded.storeProblem?.hasPrefix("Pekerjaan lama belum bisa dipindahkan: ") == true
              && unloaded.storeProblem?.contains("\nData Nail tidak bisa dibuka: ") == true)

        retries(check, folder: folder, open: { open($0) }, sql: sql)
    }

    /// Project dan pekerjaan yang gagal disimpan dicoba lagi tanpa menunggu isinya berubah.
    private static func retries(_ check: (String, Bool) -> Void, folder: (String) -> URL,
                                open: (URL) -> AppModel, sql: (String, URL) -> Void) {
        func stored(_ folder: URL) -> NailDatabase.State? { try? NailDatabase(directory: folder).load() }
        func titles(_ folder: URL) -> [String] { stored(folder)?.jobs.compactMap { try? $0.parts().title } ?? [] }
        func add(_ title: String, to model: AppModel) {
            model.prepareSchedule(project: model.newJobProject, title: title, request: title, workflow: Workflow.builtIns[0])
        }
        let blockFolders = "CREATE TRIGGER tolakProject BEFORE INSERT ON project BEGIN SELECT RAISE(ABORT, 'ditolak'); END;"
        let blockJob = "CREATE TRIGGER tolakSatu BEFORE INSERT ON job WHEN NEW.title = 'Satu' BEGIN SELECT RAISE(ABORT, 'ditolak'); END;"

        let first = folder("ulang-project"), model = open(first)
        let toko = folder("ulang-toko")
        sql(blockFolders, first)
        _ = model.addFolder(toko)
        add("Dua", to: model)
        check("project yang gagal disimpan dikabarkan sekali",
              model.toasts.count == 1 && stored(first)?.folders.isEmpty == true && titles(first) == ["Dua"])
        sql("DROP TRIGGER tolakProject;", first)
        add("Tiga", to: model)
        check("project yang tertunda ikut tersimpan pada penyimpanan berikutnya", stored(first)?.folders == model.folders)
        sql("DELETE FROM project;", first)
        add("Empat", to: model)
        model.quit()
        check("project yang sudah tersimpan tidak ditulis lagi",
              stored(first)?.folders.isEmpty == true && titles(first) == ["Dua", "Tiga", "Empat"])

        let second = folder("ulang-tutup"), closing = open(second)
        sql(blockFolders, second)
        _ = closing.addFolder(toko)
        sql("DROP TRIGGER tolakProject;", second)
        closing.quit()
        check("menutup app menyimpan project yang tertunda", stored(second)?.folders == closing.folders)

        let third = folder("ulang-kerja"), working = open(third)
        _ = working.addFolder(toko)
        sql(blockJob, third)
        add("Satu", to: working)
        add("Dua", to: working)
        add("Satu", to: working)
        check("pekerjaan lain yang tersimpan tidak membuat kegagalan dikabarkan lagi",
              working.toasts.count == 1 && titles(third) == ["Dua"])
        let removed = working.runners.first { $0.job.title == "Satu" }?.id
        working.runners.removeAll { $0.id == removed }
        sql("DROP TRIGGER tolakSatu;", third)
        add("Tiga", to: working)
        check("pekerjaan yang tertunda tersimpan, dan yang sudah dihapus tidak kembali",
              titles(third).sorted() == ["Dua", "Satu", "Tiga"])
        sql("DELETE FROM job;", third)
        add("Empat", to: working)
        check("pekerjaan yang sudah tersimpan tidak ditulis lagi", titles(third) == ["Empat"])
        sql(blockJob, third)
        add("Satu", to: working)
        check("kegagalan baru setelah pulih dikabarkan lagi", working.toasts.count == 2)
        working.runners.removeAll { $0.job.title == "Satu" }
        sql("DROP TRIGGER tolakSatu;", third)
        working.quit()
        check("menutup app tidak mengembalikan pekerjaan yang dihapus", !titles(third).contains("Satu"))
    }

    /// Dengan Claude asli dan model kecil: satu ide dari Brainstorm sampai rencana ticket.
    static func live(in project: URL, request: String?) async -> Int32 {
        var failures = 0
        func check(_ name: String, _ passed: Bool) {
            print("\(passed ? "LULUS" : "GAGAL") \(name)")
            if !passed { failures += 1 }
        }
        let state = FileManager.default.temporaryDirectory.appending(path: "nail-status-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: state) }
        let model = AppModel(store: AppModel.openStore(at: state).store)
        if let problem = model.addFolder(project) { print(problem); return 1 }
        var workflow = Workflow.builtIns[0]
        for index in workflow.stages.indices { workflow.stages[index].model = "haiku" }
        let start = Date()
        let runner = model.startJob(project: model.newJobProject, title: "Catat penjualan",
                                    request: request ?? "App web sangat sederhana untuk mencatat penjualan toko kecil. Satu halaman, satu pemakai.", workflow: workflow,
                                    theme: DesignTheme.presets[1].theme)
        await drive(runner, model) { print(String(format: "  %3.0f dtk  %@", Date().timeIntervalSince(start), $0)) }
        check("Claude asli sampai rencana ticket", runner.job.isPlanSaved)
        let screens = runner.job.designs[Stage.designID] ?? []
        check("desain mengikuti tema pilihan dan bisa diganti lagi",
              !screens.isEmpty && screens.allSatisfy { DesignTheme.fits($0) && $0.html.localizedCaseInsensitiveContains("#B4472A") })
        check("rencana ticketnya sah", !checkTicketPlan(runner.job.tickets, specPoints: runner.job.specPoints).contains(where: \.blocksApproval))
        check("ada ticket Layar", runner.job.tickets.contains(where: \.isScreen))
        check("dokumen tersimpan tanpa masalah", runner.filesError == nil && runner.conflicts.isEmpty && runner.files.folder != nil)
        try? await Task.sleep(for: .milliseconds(200))
        let again = AppModel(store: AppModel.openStore(at: state).store)
        check("status kembali setelah dibuka lagi",
              again.runners.first?.job.isPlanSaved == true && again.runners.first?.job.tickets == runner.job.tickets)
        return failures == 0 ? 0 : 1
    }

    /// Menekan tombol keputusan sampai pekerjaannya berhenti sendiri. Pertanyaan dijawab dengan pilihan pertamanya.
    private static func drive(_ runner: JobRunner, _ model: AppModel, log: (String) -> Void = { _ in }) async {
        var rounds: [String: Int] = [:]
        for _ in 0..<40 {
            await runner.waitUntilIdle()
            // Agent contoh selalu bertanya lagi, jadi jumlah putarannya dibatasi.
            if let stageID = runner.job.activeStage?.id, let asked = runner.questions[stageID], rounds[stageID, default: 0] < 4,
               let reply = questionReply(asked, answers: Dictionary(uniqueKeysWithValues: asked.enumerated().compactMap { index, question in
                   question.options.first.map { (index, .option($0)) }
               })) {
                rounds[stageID, default: 0] += 1
                log("\(stageID): \(asked.map { "\($0.text) [\($0.options.joined(separator: " | "))]" }.joined(separator: " // "))")
                runner.say(reply, stageID: stageID)
                continue
            }
            if let prompt = runner.job.stagePrompt { return log(prompt.reason) }
            guard let decision = runner.ownerDecision else { return log("Berhenti: \(runner.job.statusLine)") }
            log("\(decision.stageID ?? "") selesai, \(decision.button)")
            model.decide(decision, on: runner)
        }
    }
}
