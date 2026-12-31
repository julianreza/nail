import Foundation
import NailCloud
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
        check("semua skill ikut terpasang",
              ["brainstorm", "grill", "spec", "desain-ui", "ticket", "develop", "test", "review", "catat"].allSatisfy { AppModel.skills.text($0) != nil })
        check("folder rumah ditolak", model.addFolder(FileManager.default.homeDirectoryForCurrentUser) != nil && model.folders.isEmpty)
        check("folder bernama sama dengan project contoh dibedakan",
              model.addFolder(project) == nil && model.newJobProject == "nail (\(root.lastPathComponent))")
        check("memilih folder yang sama tidak menggandakannya", model.addFolder(project) == nil && model.folders.count == 1)
        check("folder project belum disentuh", (try? FileManager.default.contentsOfDirectory(atPath: project.path))?.isEmpty == true)

        let runner = model.startJob(project: model.newJobProject, title: "Kasir", request: "Catat penjualan", workflow: Workflow.builtIns[0],
                                    theme: DesignTheme(backdrop: .dark))
        await drive(runner, model)
        check("pekerjaan nyata menunggu persetujuan rencana ticket", runner.job.isPlanSaved && runner.ownerDecision != nil)
        check("rencana ticket dihitung Butuh Anda", model.attention.contains { $0.jobID == runner.id } )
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

        // Nail yang dibuka pemilik.
        let owner = AppModel.owner(store: AppModel.openStore(at: state).store) { _ in DemoData.adapters(speed: 0) }
        check("Nail asli hanya memuat pekerjaan pemilik",
              owner.runners.map(\.id) == [runner.id] && owner.projectNames == owner.folders.map(\.name) && owner.folders == model.folders)
        let empty = AppModel.owner(store: AppModel.openStore(at: root.appending(path: "kosong")).store)
        empty.beginNewJob()
        check("Nail asli yang baru dimulai kosong dan meminta folder",
              empty.runners.isEmpty && empty.attention.isEmpty && empty.records.isEmpty && empty.projectNames.isEmpty
              && empty.needsFolder && empty.newJobProject.isEmpty)
        check("folder pertama langsung terpilih",
              empty.addFolder(project) == nil && empty.newJobProject == "nail" && empty.projectNames == ["nail"])
        owner.quit()
        empty.quit()
        model.quit()
        again.quit()
        await cloud(check, root: root.appending(path: "supabase"))
    }

    /// Salinan ke Supabase, dengan server dan Keychain tiruan.
    private static func cloud(_ check: (String, Bool) -> Void, root: URL) async {
        func folder(_ name: String) -> URL {
            let folder = root.appending(path: name)
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            return folder
        }
        let toko = folder("toko")
        let config = CloudConfig(url: "https://uji.supabase.co", key: "sb_publishable_uji")
        /// Agentnya tidak pernah selesai.
        func open(_ folder: URL?, _ server: FakeSupabase? = nil, config: CloudConfig? = config) -> AppModel {
            let model = AppModel.demo(speed: 0, store: folder.flatMap { AppModel.openStore(at: $0).store }) { _ in
                [.claude: FakeAdapter { _ in [.init(delay: .seconds(600), event: .failed(.interrupted))] }]
            }
            guard let server else { return model }
            // Hanya jeda untuk menggabungkan perubahan yang dipercepat.
            model.startCloud(config, sessions: server, transport: { try await server.answer($0) }) {
                try await Task.sleep(for: $0 == .seconds(2) ? .milliseconds(5) : $0)
            }
            return model
        }
        func until(_ isTrue: () async -> Bool) async -> Bool {
            for _ in 0..<300 {
                if await isTrue() { return true }
                try? await Task.sleep(for: .milliseconds(10))
            }
            return false
        }
        func isUpToDate(_ model: AppModel) -> Bool { if case .upToDate = model.cloudStatus { true } else { false } }
        func add(_ title: String, to model: AppModel) {
            model.prepareSchedule(project: model.newJobProject, title: title, request: title, workflow: Workflow.builtIns[0])
        }
        func stored(_ folder: URL) -> [String: SavedJob] {
            let jobs = (try? NailDatabase(directory: folder).load().jobs) ?? []
            return Dictionary(jobs.map { ($0.job.title, $0) }) { $1 }
        }

        // Setiap penyimpanan memicu unggahan.
        let server = FakeSupabase(token: "lama"), model = open(folder("unggah"), server)
        let started = await until { isUpToDate(model) }
        check("sesi yang tersimpan dilanjutkan saat app dibuka", started && model.cloudUser?.email == "ani@example.com")
        func sends(_ table: String, _ act: () -> Void) async -> Bool {
            await server.forgetRows()
            act()
            return await until { await server.rows(table).isEmpty == false && isUpToDate(model) }
        }
        var sent = await sends("projects") { _ = model.addFolder(toko) }
        check("menyimpan project memicu unggahan", sent)
        sent = await sends("jobs") { add("Satu", to: model) }
        check("menyimpan pekerjaan memicu unggahan", sent)
        var workflow = model.workflows[0]
        workflow.name = "Fitur toko"
        sent = await sends("workflows") { model.saveWorkflow(workflow) }
        let names = await server.rows("workflows").map { $0["name"] as? String }
        check("menyimpan alur memicu unggahan alur yang baru", sent && names == ["Fitur toko"])

        // Jaringan yang tidak pernah menjawab tidak menahan apa pun.
        let silent = FakeSupabase(token: "lama", mode: .hanging), slow = folder("menggantung"), stuck = open(slow, silent)
        _ = stuck.addFolder(toko)
        add("Satu", to: stuck)
        let isWaiting = await until { await silent.requests > 1 && stuck.cloudStatus == .uploading }
        add("Dua", to: stuck)
        check("transport yang tidak menjawab tidak menahan penyimpanan", isWaiting && Set(stored(slow).keys) == ["Satu", "Dua"])
        let quitAt = Date()
        stuck.quit()
        check("quit() tidak menunggu unggahan", isWaiting && stuck.isQuitting && Date().timeIntervalSince(quitAt) < 1)
        stuck.signOutOfCloud()
        let isOut = await until { stuck.cloudStatus == .signedOut(expired: false) }
        check("Keluar langsung terlihat walau server tidak menjawab", isOut && stuck.toasts.isEmpty)

        // Nail ditutup saat agent bekerja.
        let halted = folder("terhenti"), before = open(halted)
        _ = before.addFolder(toko)
        before.startJob(project: before.newJobProject, title: "Bekerja", request: "Bekerja", workflow: Workflow.builtIns[0])
        add("Diam", to: before)
        let wasRunning = await until { stored(halted)["Bekerja"]?.records.isEmpty == false }
        before.quit()
        let old = stored(halted)
        let copy = FakeSupabase(token: "lama"), reopened = open(halted, copy)
        let isCopied = await until { isUpToDate(reopened) }
        let new = stored(halted)
        func isHalted(_ status: StageStatus?) -> Bool { if case .failed = status { true } else { false } }
        check("tahap yang terhenti tersimpan sebagai gagal saat app dibuka lagi",
              wasRunning && old["Bekerja"]?.wasRunning == true && new["Bekerja"]?.wasRunning == false
              && isHalted(new["Bekerja"]?.job.stageStatus["brainstorm"]))
        check("pekerjaan lain tidak ditulis ulang", old["Diam"] != nil && old["Diam"]?.savedAt == new["Diam"]?.savedAt)
        let uploaded = await copy.rows("jobs").first { $0["title"] as? String == "Bekerja" }
        let statuses = (uploaded?["stages"] as? [[String: Any]] ?? []).compactMap { $0["status"] as? String }
        let ends = await copy.rows("runs").map { $0["ended_at"] is String }
        check("server menerima tahap yang terhenti, bukan yang berjalan",
              isCopied && statuses.contains("failed") && !statuses.contains("running") && ends == [true])
        let file = halted.appending(path: "nail.sqlite"), bytes = try? Data(contentsOf: file)
        _ = open(halted)
        try? await Task.sleep(for: .milliseconds(100))
        check("tahap yang terhenti hanya ditulis sekali", bytes != nil && (try? Data(contentsOf: file)) == bytes)

        // Server menolak sesinya.
        let refusing = FakeSupabase(token: "lama", mode: .refused), expired = open(folder("habis"), refusing)
        let isExpired = await until { expired.cloudStatus == .signedOut(expired: true) }
        _ = expired.addFolder(toko)
        add("Satu", to: expired)
        add("Dua", to: expired)
        try? await Task.sleep(for: .milliseconds(100))
        let requests = await refusing.requests
        check("sesi yang ditolak dikabarkan sekali",
              isExpired && requests == 1 && expired.toasts.map(\.text) == ["Login Supabase habis. Masuk lagi di Setting."])

        // Dibuka tanpa internet: masih login, tetapi pemiliknya belum diketahui.
        let offline = open(folder("tanpa-internet"), FakeSupabase(token: "lama", mode: .offline))
        let isOffline = await until { offline.cloudStatus == .waiting(.offline) }
        check("dibuka tanpa internet tidak mengeluarkan pemilik", isOffline && offline.cloudUser == nil)

        // Login.
        let door = FakeSupabase(token: nil), visitor = open(folder("login"), door)
        let isClosed = await until { visitor.cloudStatus == .signedOut(expired: false) }
        check("tanpa sesi tersimpan pemilik diminta login", isClosed && visitor.toasts.isEmpty)
        var problems: [String?] = []
        for (mode, password) in [(FakeSupabase.Mode.normal, "salah"), (.offline, "benar"), (.busy, "benar"), (.blocked, "benar")] {
            await door.set(mode)
            await visitor.signInToCloud(email: "ani@example.com", password: password)
            problems.append(visitor.cloudLoginProblem)
        }
        check("setiap kegagalan login punya alasannya", problems == [
            "Email atau sandi salah.",
            "Tidak ada internet. Coba lagi setelah tersambung.",
            "Supabase belum bisa dihubungi. Coba lagi sebentar lagi.",
            "Supabase menolak login: Akun ditangguhkan",
        ] && visitor.cloudStatus == .signedOut(expired: false))
        await door.set(.normal)
        await door.refuseSaving()
        let attempts = await door.requests
        async let first: Void = visitor.signInToCloud(email: "ani@example.com", password: "benar")
        async let second: Void = visitor.signInToCloud(email: "ani@example.com", password: "benar")
        _ = await (first, second)
        let isIn = await until { isUpToDate(visitor) && !visitor.isCloudSessionSaved }
        let logins = await door.logins
        check("klik ganda hanya login sekali", isIn && logins == 1 && attempts == 4
              && visitor.cloudUser?.email == "ani@example.com" && visitor.cloudLoginProblem == nil && !visitor.isSigningInToCloud)

        // Tanpa konfigurasi, dan app contoh yang tidak memiliki database.
        let untouched = FakeSupabase(token: "lama")
        let models = [open(folder("tanpa-konfigurasi"), untouched, config: nil), open(nil, untouched)]
        for model in models {
            _ = model.addFolder(toko)
            add("Satu", to: model)
            await model.signInToCloud(email: "ani@example.com", password: "benar")
        }
        try? await Task.sleep(for: .milliseconds(100))
        let contacts = await untouched.requests + untouched.keychainUses
        check("tanpa konfigurasi atau database tidak ada jaringan dan Keychain",
              contacts == 0 && models.allSatisfy { $0.cloud == nil && $0.cloudStatus == nil })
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
        // Hanya namanya; Keychain tidak dibuka.
        func service(_ path: String) -> String {
            KeychainItem.supabaseTrial(for: URL(filePath: path, directoryHint: .isDirectory)).service
        }
        let own = service(trial.path)
        check("login --data terpisah per folder dan dari login pemilik",
              own != service(other.path) && own.hasPrefix("nail-supabase-uji-") && KeychainItem.supabase.service == "nail-supabase")
        check("folder --data yang ditulis berbeda memakai login yang sama",
              own == service(trial.path + "/") && own == service(other.path + "/../setelan-uji"))
        // Nilai tetap, supaya nama yang berubah di setiap pembukaan app ketahuan.
        check("nama login --data sama setiap kali dibuka", service("/nail/contoh") == "nail-supabase-uji-eed9f95cb4caf0b2")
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
        await team(check, folder: folder, open: { open($0) }, sql: sql)
    }

    /// Tim pemilik: tersimpan, disalin ke pekerjaan, dan pengisian pertama alur lama.
    private static func team(_ check: (String, Bool) -> Void, folder: (String) -> URL,
                             open: (URL) -> AppModel, sql: (String, URL) -> Void) async {
        // Data dari versi sebelum ada peran.
        let old = folder("sebelum-tim")
        var mine = Workflow.builtIns[0]
        mine.name = "Fitur toko"
        mine.stages[5].model = "haiku"
        for index in mine.stages.indices { mine.stages[index].roleID = nil }
        _ = AppModel.openStore(at: old)
        try? NailDatabase(directory: old).save(WorkflowChanges(library: [mine] + Workflow.builtIns.dropFirst(), base: Workflow.builtIns))
        let first = open(old)
        check("alur lama mendapat peran dan isi lainnya tetap", first.workflows == [mine.withDefaultRoles()] + Workflow.builtIns.dropFirst())
        mine = first.workflows[0]
        mine.stages[6].roleID = nil
        first.saveWorkflow(mine)
        check("Tanpa peran pilihan pemilik tidak diisi lagi", open(old).workflows[0].stages[6].roleID == nil)
        sql("UPDATE team SET body = 'rusak'", old)
        let damaged = open(old)
        check("tim rusak memakai tim bawaan tanpa mengisi alur",
              damaged.team == Role.builtIns && damaged.workflows[0].stages[6].roleID == nil && damaged.storeProblem != nil)

        // Ketikan terakhir sebelum app ditutup, dan salinan di pekerjaan.
        let place = folder("tim"), model = open(place)
        _ = model.addFolder(folder("toko-tim"))
        func job(_ model: AppModel, _ title: String) -> Job? {
            model.prepareSchedule(project: model.newJobProject, title: title, request: title, workflow: Workflow.builtIns[2])
            return model.runners.first { $0.job.title == title }?.job
        }
        let before = job(model, "Sebelum")
        var qa = model.team[4]
        qa.name = " Penguji "
        qa.way = "Coba dua kali."
        model.updateRole(qa)
        let after = job(model, "Sesudah")
        check("pekerjaan baru memakai isi peran terbaru",
              after?.stage("test")?.role?.way == "Coba dua kali." && after?.stage("test")?.worker == "Penguji")
        check("pekerjaan lama memakai salinannya", before?.stage("test")?.worker == "QA")
        qa.name = "pm"
        qa.way = "Tidak boleh masuk"
        model.updateRole(qa)
        check("nama kembar tidak disimpan", model.team[4].name == "Penguji" && model.team[4].way == "Coba dua kali.")
        model.quit()
        let again = open(place)
        check("ketikan terakhir tersimpan saat app ditutup", again.team == model.team)
        check("salinan peran di pekerjaan bertahan",
              again.runners.first { $0.job.title == "Sebelum" }?.job.stage("test")?.role == Role.builtIns[4])

        let held = again.heldStages("qa").map(\.workflow.id)
        check("tahap yang dipegang ditemukan di semua alur", held == ["fitur-baru", "perbaiki-bug", "perubahan-kecil"])
        let whole = again.team
        again.deleteRole("developer")
        check("peran yang dihapus tetap hilang", open(place).team.map(\.id) == ["pm", "desainer", "tech-lead", "qa"]
              && again.toasts.last?.text == "Peran Developer dihapus")
        check("pekerjaan baru tanpa peran yang dihapus", job(again, "Tanpa")?.stage("develop")?.worker == "Claude")
        again.toasts.last { $0.actionTitle == "Urungkan" }?.action()
        check("Urungkan mengembalikan peran ke tempatnya", again.team == whole && open(place).team == whole
              && again.heldStages("developer").count == 3)

        let extra = again.addRole()
        check("peran baru tersimpan", open(place).team.last == extra && extra.name == "Peran baru")
        again.resetRole("qa")
        check("Kembalikan bawaan hanya mengubah peran itu", again.team == Role.builtIns + [extra] && open(place).team == again.team)
        again.deleteRole("qa")
        var twin = extra
        twin.name = "QA"
        again.updateRole(twin)
        again.restoreBuiltInRoles()
        check("peran yang dipulihkan tidak bernama kembar", Set(again.team.map(\.name)).count == 6)
        for role in again.team { again.deleteRole(role.id) }
        check("tim boleh kosong", open(place).team.isEmpty)
        again.restoreBuiltInRoles()
        check("tim bawaan bisa dipulihkan", again.team == Role.builtIns && open(place).team == Role.builtIns)

        sql("CREATE TRIGGER tolakTim BEFORE INSERT ON team BEGIN SELECT RAISE(ABORT, 'ditolak'); END;", place)
        again.toasts = []
        again.resetRole("qa")
        again.deleteRole("qa")
        check("tim yang gagal disimpan dikabarkan", again.toasts.first?.text.hasPrefix("Tim tidak disimpan. ") == true)
        sql("DROP TRIGGER tolakTim", place)
        again.quit()
        check("tim yang tertunda ditulis saat app ditutup", open(place).team.count == 4)

        again.openStage("test", in: "perbaiki-bug")
        check("tahap membuka alurnya", again.selection == .workflows && again.requestedWorkflowID == "perbaiki-bug"
              && again.requestedStageID == "test")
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
    static func drive(_ runner: JobRunner, _ model: AppModel, log: (String) -> Void = { _ in }) async {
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
            // Rencana di project nyata menyalakan agent, jadi pemeriksanya yang memutuskan.
            if runner.job.isPlanSaved { return log("Rencana ticket menunggu") }
            if let prompt = runner.job.stagePrompt { return log(prompt.reason) }
            guard let decision = runner.ownerDecision else { return log("Berhenti: \(runner.job.statusLine)") }
            log("\(decision.stageID ?? "") selesai, \(decision.button)")
            model.decide(decision, on: runner)
        }
    }
}

/// Supabase dan item Keychain tiruan untuk satu akun, ani@example.com dengan sandi "benar".
private actor FakeSupabase: SessionStore {
    /// `hanging` hanya menahan data dan logout. `refused` menolak sesinya, `blocked` menolak loginnya.
    nonisolated enum Mode { case normal, hanging, offline, busy, refused, blocked }

    private var token: String?, mode: Mode, canSave = true
    private var bodies: [String: Data] = [:]
    private(set) var requests = 0, logins = 0, keychainUses = 0

    init(token: String?, mode: Mode = .normal) {
        self.token = token
        self.mode = mode
    }

    func set(_ mode: Mode) { self.mode = mode }
    func refuseSaving() { canSave = false }
    func forgetRows() { bodies = [:] }

    /// Baris yang terakhir diterima satu tabel.
    func rows(_ table: String) -> sending [[String: Any]] {
        bodies[table].flatMap { try? JSONSerialization.jsonObject(with: $0) as? [[String: Any]] } ?? []
    }

    func read() -> String? {
        keychainUses += 1
        return token
    }

    func save(_ refreshToken: String) -> Bool {
        keychainUses += 1
        if canSave { token = refreshToken }
        return canSave
    }

    func delete() {
        keychainUses += 1
        token = nil
    }

    func answer(_ request: URLRequest) async throws -> (Data, Int) {
        requests += 1
        let isLogin = request.url!.path == "/auth/v1/token"
        switch mode {
        case .hanging where !isLogin: try await Task.sleep(for: .seconds(3600))
        case .offline: throw URLError(.notConnectedToInternet)
        case .busy: return (Data(), 503)
        case .refused:
            let body = #"{"code":400,"error_code":"refresh_token_not_found","msg":"Invalid Refresh Token: Refresh Token Not Found"}"#
            return (Data(body.utf8), isLogin ? 400 : 401)
        case .blocked: return (Data(#"{"msg":"Akun ditangguhkan"}"#.utf8), 403)
        case .normal, .hanging: break
        }
        let body = request.httpBody ?? Data()
        guard isLogin else {
            if request.httpMethod == "POST" { bodies[request.url!.lastPathComponent] = body }
            return (Data(), 204)
        }
        if let password = try JSONDecoder().decode([String: String].self, from: body)["password"] {
            guard password == "benar" else { return (Data(#"{"error_code":"invalid_credentials"}"#.utf8), 400) }
            logins += 1
        }
        return (Data("""
            {"access_token":"a","refresh_token":"baru","expires_in":3600,
             "user":{"id":"6F0C7C0E-0000-4000-8000-000000000001","email":"ani@example.com"}}
            """.utf8), 200)
    }
}
