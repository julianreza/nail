import AppKit
import NailCore
import SwiftUI

@main
@MainActor
enum Main {
    static func main() {
        let arguments = CommandLine.arguments
        if let flag = arguments.firstIndex(of: "--snapshot"), arguments.indices.contains(flag + 1) {
            // Argumen kedua yang opsional menyaring nama foto, mis. `--snapshot shots kit-dasar`,
            // atau mengambil satu bagian supaya bisa dibagi ke beberapa mesin, mis. `--snapshot shots 2/4`.
            let only = arguments.indices.contains(flag + 2) && !arguments[flag + 2].hasPrefix("-")
                ? arguments[flag + 2] : nil
            do {
                try Snapshots.write(to: URL(fileURLWithPath: arguments[flag + 1]), only: only)
                exit(0)
            } catch {
                FileHandle.standardError.write(Data("Foto layar gagal: \(error)\n".utf8))
                exit(1)
            }
        }
        if let flag = arguments.firstIndex(of: "--demo-verify") {
            let speed = arguments.indices.contains(flag + 1) ? Double(arguments[flag + 1]) ?? 0.05 : 0.05
            let answer = arguments.indices.contains(flag + 2) ? answer(arguments[flag + 2]) : .once
            // Pemeriksaan ini butuh main actor; RunLoop memutar antreannya sampai selesai.
            let box = ExitBox()
            Task { @MainActor in
                box.code = await DemoRun.verify(speed: speed, answer: answer)
                box.done = true
            }
            while !box.done {
                RunLoop.main.run(until: Date().addingTimeInterval(0.02))
            }
            exit(box.code)
        }
        // Memeriksa kunci dan penyiapan HTML Stitch tanpa memakai kuota: <html masuk> <html keluar>.
        if let flag = arguments.firstIndex(of: "--stitch-verify"), arguments.indices.contains(flag + 2) {
            let source = arguments[flag + 1], target = arguments[flag + 2]
            Task {
                do {
                    try await StitchClient(key: { await StitchKey.read() }).check()
                    print("LULUS kunci diterima Stitch")
                    let page = try await DesignLocalizer.localize(String(contentsOfFile: source, encoding: .utf8))
                    try page.html.write(toFile: target, atomically: true, encoding: .utf8)
                    print("LULUS halaman disiapkan, \(page.html.utf8.count / 1000) KB, \(page.missing) berkas gagal")
                    // Gambar dari kanvas yang sama dengan app: tanpa skrip dan tanpa jaringan.
                    let window = NSWindow(contentRect: CGRect(x: -20000, y: 0, width: 390, height: 884),
                                          styleMask: .borderless, backing: .buffered, defer: false)
                    window.contentView = NSHostingView(rootView: DesignWebView(
                        html: page.html, pageWidth: 390, picking: false, pins: []) { _, _ in })
                    window.orderFrontRegardless()
                    try await Task.sleep(for: .seconds(2))
                    func find(_ view: NSView?) -> DesignPage? {
                        view as? DesignPage ?? view?.subviews.lazy.compactMap { find($0) }.first
                    }
                    if let image = try await find(window.contentView)?.takeSnapshot(configuration: nil).tiffRepresentation {
                        try NSBitmapImageRep(data: image)?.representation(using: .png, properties: [:])?
                            .write(to: URL(filePath: target + ".png"))
                    }
                    exit(page.missing == 0 ? 0 : 1)
                } catch {
                    print("GAGAL \(error)")
                    exit(1)
                }
            }
            NSApplication.shared.setActivationPolicy(.prohibited)
            NSApplication.shared.run()
        }
        if let flag = arguments.firstIndex(of: "--demo-log"), arguments.indices.contains(flag + 1) {
            DemoRun.logSeconds = Double(arguments[flag + 1]) ?? 6
        }
        // Folder data lain, untuk pemeriksaan. Tanpa folder app berhenti, supaya data pemilik tidak ikut terbuka.
        if let flag = arguments.firstIndex(where: { $0 == "--data" || $0.hasPrefix("--data=") }) {
            let path = arguments[flag] == "--data" && arguments.indices.contains(flag + 1) ? arguments[flag + 1] : ""
            guard !path.isEmpty, !path.hasPrefix("-") else {
                FileHandle.standardError.write(Data("--data butuh folder: --data <folder>\n".utf8))
                exit(1)
            }
            AppModel.storeFolder = URL(filePath: path, directoryHint: .isDirectory)
            AppModel.testDefaults = AppModel.testDefaults(for: AppModel.storeFolder)
        }
        if let flag = arguments.firstIndex(of: "--newjob-verify") {
            let speed = arguments.indices.contains(flag + 1) ? Double(arguments[flag + 1]) ?? 0.05 : 0.05
            let box = ExitBox()
            Task { @MainActor in
                box.code = await DemoRun.verifyNewJob(speed: speed)
                box.done = true
            }
            while !box.done {
                RunLoop.main.run(until: Date().addingTimeInterval(0.02))
            }
            exit(box.code)
        }
        if arguments.contains("--features-verify") {
            let box = ExitBox()
            Task { @MainActor in
                box.code = await DemoRun.verifyFeatures()
                box.done = true
            }
            while !box.done {
                RunLoop.main.run(until: Date().addingTimeInterval(0.02))
            }
            exit(box.code)
        }
        // Pohon keputusan di jendela sungguhan dengan agent palsu: --tree-verify <folder foto>.
        if let flag = arguments.firstIndex(of: "--tree-verify"), arguments.indices.contains(flag + 1) {
            let photos = URL(fileURLWithPath: arguments[flag + 1])
            Task { @MainActor in exit(await TreeCheck.run(photos: photos)) }
            NSApplication.shared.setActivationPolicy(.accessory)
            NSApplication.shared.run()
        }
        // Layar Tim di jendela sungguhan: --team-verify <folder foto>.
        if let flag = arguments.firstIndex(of: "--team-verify"), arguments.indices.contains(flag + 1) {
            let photos = URL(fileURLWithPath: arguments[flag + 1])
            Task { @MainActor in exit(await TeamCheck.run(photos: photos)) }
            NSApplication.shared.setActivationPolicy(.accessory)
            NSApplication.shared.run()
        }
        // Pohon keputusan dengan Claude asli, memakai sedikit kuota: --tree-live <folder project> <folder hasil>.
        if let flag = arguments.firstIndex(of: "--tree-live"), arguments.indices.contains(flag + 2) {
            let folders = (URL(fileURLWithPath: arguments[flag + 1]), URL(fileURLWithPath: arguments[flag + 2]))
            Task { @MainActor in exit(await TreeLive.run(project: folders.0, output: folders.1)) }
            NSApplication.shared.setActivationPolicy(.accessory)
            NSApplication.shared.run()
        }
        // Uji nyata yang memakai sedikit kuota Claude: --claude-verify <folder project>.
        if let flag = arguments.firstIndex(of: "--claude-verify"), arguments.indices.contains(flag + 1) {
            let folder = URL(fileURLWithPath: arguments[flag + 1])
            Task { exit(await ClaudeCheck.run(in: folder)) }
            RunLoop.main.run()
        }
        // Menyiapkan tema desain lama: --theme-verify <salinan pekerjaan.json> <folder hasil>.
        if let flag = arguments.firstIndex(of: "--theme-verify"), arguments.indices.contains(flag + 2) {
            let files = (URL(fileURLWithPath: arguments[flag + 1]), URL(fileURLWithPath: arguments[flag + 2]))
            Task { @MainActor in exit(await ThemeCheck.live(job: files.0, output: files.1)) }
            RunLoop.main.run()
        }
        // Satu ide sampai rencana ticket dengan Claude asli: --project-verify <folder project> [permintaan].
        if let flag = arguments.firstIndex(of: "--project-verify"), arguments.indices.contains(flag + 1) {
            let folder = URL(fileURLWithPath: arguments[flag + 1])
            let request = arguments.indices.contains(flag + 2) ? arguments[flag + 2] : nil
            Task { @MainActor in exit(await ProjectCheck.live(in: folder, request: request)) }
            RunLoop.main.run()
        }
        // Develop dengan Claude asli dan model kecil: --develop-verify <folder project git> <folder status> <batas|fitur|mulai|lanjut|peran>.
        if let flag = arguments.firstIndex(of: "--develop-verify") {
            guard arguments.indices.contains(flag + 3) else {
                print("Pakai: --develop-verify <folder project> <folder status> <batas|fitur|mulai|lanjut|peran>")
                exit(2)
            }
            let folders = (URL(fileURLWithPath: arguments[flag + 1]), URL(fileURLWithPath: arguments[flag + 2]))
            Task { @MainActor in exit(await ProjectCheck.liveDevelop(in: folders.0, state: folders.1, step: arguments[flag + 3])) }
            RunLoop.main.run()
        }
        // Mode periksa yang salah ketik atau belum ada tidak boleh membuka Nail biasa dengan data pemilik.
        if let unknown = arguments.dropFirst().first(where: { $0.hasPrefix("--") && !$0.hasPrefix("--data") && $0 != "--demo-log" }) {
            FileHandle.standardError.write(Data("Perintah tidak dikenal atau kurang lengkap: \(unknown)\n".utf8))
            exit(64)
        }
        // Bukan async: SwiftUI harus menjalankan app dengan RunLoop biasa, supaya Task
        // dari pekerjaan benar-benar dieksekusi.
        NailApp.main()
    }

    /// Jawaban kartu izin yang dipilih lewat argumen.
    private static func answer(_ name: String) -> PermissionDecision {
        switch name {
        case "always": .always
        case "deny": .deny
        default: .once
        }
    }

    /// Kotak hasil untuk `--demo-verify`, supaya main() tetap sinkron.
    private final class ExitBox {
        var code: Int32 = 1
        var done = false
    }
}

struct NailApp: App {
    /// Hanya memuat pekerjaan pemilik. Di `--demo-log` pekerjaan contoh berjalan sendiri dengan jeda.
    @State private var model: AppModel
    private let defaults = AppModel.testDefaults ?? .standard
    /// macOS mencatat ukuran jendela di setelan pemilik; dengan `--data` tidak dicatat.
    private let restoration: SceneRestorationBehavior = AppModel.testDefaults == nil ? .automatic : .disabled

    init() {
        // 2,4 detik per langkah: lebih lama dari gerakan rel (450 ms), jadi setiap
        // perpindahan tahap sempat terlihat dan tidak terpotong yang berikutnya.
        // `--demo-log` adalah pemeriksaan, jadi tidak menyentuh setelan pemilik.
        let model: AppModel
        if DemoRun.logSeconds > 0 {
            model = AppModel.demo(speed: 6)
        } else {
            let opened = AppModel.openStore(at: AppModel.storeFolder)
            model = AppModel.owner(defaults: defaults, store: opened.store, storeProblem: opened.problem)
        }
        // Pemilik mulai dari gambaran seluruhnya, bukan dari satu pekerjaan.
        model.select(.dashboard)
        _model = State(initialValue: model)
        // Di `--demo-log` tidak ada `store`, jadi jaringan dan Keychain tidak dibuka.
        model.startCloud(AppModel.bundledCloudConfig,
                         sessions: AppModel.testDefaults == nil ? KeychainItem.supabase : .supabaseTrial(for: AppModel.storeFolder))
        model.claudeCheck = { [weak model, defaults] in await model?.checkClaude(remembering: defaults) }
        model.startAppDuties()
    }

    var body: some Scene {
        Window("Nail", id: "utama") {
            RootView(model: model, splash: true)
                .frame(minWidth: 1000, minHeight: 640)
                .defaultAppStorage(defaults)
                // `--demo-log` mencetak gerak ticket dari app yang benar-benar berjalan.
                .task { await DemoRun.watch(model) }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1440, height: 900)
        .restorationBehavior(restoration)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Pekerjaan Baru…") { model.beginNewJob() }
                    .keyboardShortcut("n", modifiers: [.command])
                Button("Pencarian Cepat…") { model.showsPalette.toggle() }
                    .keyboardShortcut("k", modifiers: [.command])
                    .disabled(model.showsNewJob || model.openDocument != nil)
            }
            CommandGroup(replacing: .appInfo) { AboutCommand() }
            CommandGroup(replacing: .appSettings) { SettingsCommand(model: model) }
            // Galeri komponen tetap bisa dibuka, sekarang dari menu Jendela.
            CommandGroup(after: .windowList) { GalleryCommand() }
        }

        Window("Galeri Komponen", id: "galeri") {
            KitGallery().frame(minWidth: 1000, minHeight: 700)
        }
        .defaultSize(width: 1440, height: 900)
        .restorationBehavior(restoration)

        Window("Tentang Nail", id: "tentang") {
            NoticesView().frame(minWidth: 520, minHeight: 420)
        }
        .restorationBehavior(restoration)

        MenuBarExtra {
            MenuBarContent(model: model)
        } label: {
            let count = model.attention.count
            Image(systemName: count > 0 ? "bell.badge" : "bell")
            if count > 0 { Text("\(count)") }
        }
        .menuBarExtraStyle(.window)
    }
}

/// Menghubungkan isi menu bar dengan jendela utama.
private struct MenuBarContent: View {
    let model: AppModel
    @Environment(\.openWindow) private var openWindow
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        MenuBarView(model: model) {
            dismiss()
            openWindow(id: "utama")
            NSApp.activate()
        }
    }
}

/// Menu app → "Tentang Nail", membuka jendela pemberitahuan lisensi.
struct AboutCommand: View {
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button("Tentang Nail") { openWindow(id: "tentang") }
    }
}

/// Menu app → "Setting…". Jendela utama dibuka dulu, kalau-kalau sedang tertutup.
private struct SettingsCommand: View {
    let model: AppModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button("Setting…") {
            openWindow(id: "utama")
            model.openSettings()
        }
        .keyboardShortcut(",", modifiers: [.command])
        .disabled(model.showsNewJob || model.openDocument != nil)
    }
}

/// Menu Jendela → "Galeri Komponen".
struct GalleryCommand: View {
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button("Galeri Komponen") { openWindow(id: "galeri") }
            .keyboardShortcut("g", modifiers: [.command, .shift])
    }
}

/// Pemberitahuan lisensi affectUI, ikut dibungkus ke Nail.app (spec bagian 10).
struct NoticesView: View {
    @State private var notices = NoticesView.load()

    var body: some View {
        ScrollView {
            Text(notices)
                .font(.nailMono(12))
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(24)
        }
        .background(Theme.base)
        .foregroundStyle(Theme.text)
    }

    private static func load() -> String {
        if let url = Bundle.main.url(forResource: "THIRD_PARTY_NOTICES", withExtension: "md"),
           let text = try? String(contentsOf: url, encoding: .utf8) {
            return text
        }
        // Saat dijalankan dari .build tanpa bundel app, pakai berkas di repo.
        let local = URL(fileURLWithPath: "THIRD_PARTY_NOTICES.md")
        if let text = try? String(contentsOf: local, encoding: .utf8) {
            return text
        }
        return "Pemberitahuan lisensi tidak ditemukan."
    }
}

/// Jendela uji di luar layar yang mengaku aktif, supaya tombol keyboard diproses seperti
/// di jendela yang dipakai tanpa merebut fokus dari app lain.
private final class VerifyWindow: NSWindow {
    override var isKeyWindow: Bool { true }
    override var canBecomeKey: Bool { true }
}

/// Pemeriksaan alur tanpa jendela: menjalankan pekerjaan contoh sampai digabung, sambil
/// menjawab permintaan izin dan menekan tombol keputusan yang sama dengan tombol di layar.
///
/// Dipakai karena mesin ini tidak bisa mengambil gambar layar app yang sedang berjalan.
@MainActor
enum DemoRun {
    /// Lama `--demo-log` mencetak keadaan sebelum app ditutup. 0 berarti tidak mencetak.
    static var logSeconds: Double = 0

    static func verify(speed: Double, answer: PermissionDecision = .once) async -> Int32 {
        let model = AppModel.demo(speed: speed)
        print("Pekerjaan contoh: \(model.runners.count), menunggu Anda: \(model.attention.count)")
        for runner in model.runners {
            print("- \(runner.job.title) — \(runner.job.statusLine)")
        }

        guard let runner = model.runners.first else {
            print("Tidak ada pekerjaan contoh.")
            return 1
        }
        model.select(.job(runner.id))

        var states: Set<String> = []
        var answers: [String] = []
        var pressed: [String] = []
        var retried = false
        let deadline = Date().addingTimeInterval(120)

        while Date() < deadline {
            for ticket in runner.job.tickets {
                states.insert("\(ticket.id) \(ticket.statusLabel(in: runner.job.workflow))")
            }
            if let permission = runner.permissions.first {
                if !retried {
                    // Tombol Ulangi: permintaan izinnya dibuang dan tahapnya dijalankan lagi.
                    retried = true
                    pressed.append("Ulangi")
                    print("Keputusan: \(permission.ticketID) diulang lewat tombol Ulangi")
                    model.retry(permission.ticketID, on: runner)
                } else {
                    answers.append("\(permission.ticketID) \(permission.ask.text)")
                    print("Izin: \(permission.ticketID) minta \(permission.ask.text) → \(answer)")
                    model.answer(permission, on: runner, answer)
                }
            }
            if let decision = runner.ownerDecision {
                pressed.append(decision.button)
                print("Keputusan: \(runner.caption(for: decision)) → \(decision.button)")
                model.decide(decision, on: runner)
            }
            if runner.job.phase == .merged { break }
            try? await Task.sleep(for: .milliseconds(10))
        }

        print("Ticket yang bergerak: \(states.count) keadaan berbeda")
        for state in states.sorted() {
            print("  \(state)")
        }
        print("Izin dijawab: \(answers.joined(separator: "; "))")
        print("Tombol ditekan: \(pressed.joined(separator: " → "))")

        // Tombol Lanjut pada pekerjaan yang menunggu balasan percakapan.
        var lanjut = false
        if let chat = model.runners.first(where: { if case .proceed? = $0.ownerDecision { true } else { false } }),
           let decision = chat.ownerDecision {
            let before = chat.job.statusLine
            model.decide(decision, on: chat)
            let moved = await wait { chat.job.statusLine != before }
            lanjut = moved
            print("Tombol \(decision.button) pada \(chat.job.title): \(before) → \(chat.job.statusLine)")
        }

        let done = runner.job.phase == .merged && lanjut
        print(done
              ? "Periksa: \(runner.job.title) sampai digabung (\(runner.job.tickets.count) ticket), dan tombol Lanjut bekerja."
              : "Periksa: belum lengkap, fase \(runner.job.phase.rawValue), lanjut \(lanjut).")
        return done ? 0 : 1
    }

    /// Membuat pekerjaan baru dengan satu tahap sisipan, menjalankannya dengan agent
    /// palsu sampai digabung, lalu memastikan tahap sisipan itu benar-benar dijalankan.
    static func verifyNewJob(speed: Double) async -> Int32 {
        let model = AppModel.demo(speed: speed)
        guard let base = model.workflows.first(where: { $0.id == "perubahan-kecil" }) else {
            print("Periksa: alur perubahan-kecil tidak ada.")
            return 1
        }
        var draft = WorkflowDraft(base)
        let inserted = draft.insert(kind: .check, name: "Cek keamanan", skill: "keamanan", at: 2)
        print("Sisip tahap \(inserted): \(draft.workflow.stages.map(\.name).joined(separator: " → "))")
        guard draft.canSave else {
            print("Periksa: alur sisipan tidak sah: \(draft.issues.map(\.message))")
            return 1
        }

        model.newJobText = "Tombol login error waktu diklik"
        model.newJobProject = "nail"
        model.newJobWorkflowID = "perubahan-kecil"
        let runner = model.startJob(project: "nail", title: "Tombol login error",
                                    request: "Tombol login error waktu diklik", workflow: draft.workflow)
        print("Pekerjaan baru: \(runner.job.title), \(runner.job.tickets.count) ticket, alur \(runner.job.workflow.name)")

        var pressed: [String] = []
        let deadline = Date().addingTimeInterval(120)
        while Date() < deadline {
            if let decision = runner.ownerDecision {
                pressed.append(decision.button)
                model.decide(decision, on: runner)
            }
            if runner.job.phase == .merged { break }
            try? await Task.sleep(for: .milliseconds(10))
        }

        let reached = runner.job.tickets.first?.reachedStages.contains(inserted) == true
        print("Tombol ditekan: \(pressed.joined(separator: " → "))")
        print("Tahap sisipan dijalankan: \(reached)")
        print(runner.job.phase == .merged && reached
              ? "Periksa: pekerjaan baru sampai digabung dan tahap sisipan ikut berjalan."
              : "Periksa: belum lengkap, fase \(runner.job.phase.rawValue), sisipan \(reached).")
        return runner.job.phase == .merged && reached ? 0 : 1
    }

    /// Mencoba pencarian cepat dengan tombol keyboard sungguhan di jendela, lalu jadwal,
    /// toast, dan ringkasan kembali dengan waktu buatan.
    static func verifyFeatures() async -> Int32 {
        var failures = 0
        func check(_ name: String, _ passed: Bool) {
            print("\(passed ? "LULUS" : "GAGAL") \(name)")
            if !passed { failures += 1 }
        }
        NSApplication.shared.setActivationPolicy(.accessory)
        // `--features-verify develop` hanya memeriksa Develop.
        if CommandLine.arguments.last == "develop" {
            await ProjectCheck.develop(check)
            return failures == 0 ? 0 : 1
        }
        let model = AppModel.demo(speed: 0)
        // Titik kliknya dihitung dengan sidebar terbuka, apa pun pilihan pemilik di Mac ini.
        var overrides = UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain)
        overrides["sidebarExpanded"] = true
        UserDefaults.standard.setVolatileDomain(overrides, forName: UserDefaults.argumentDomain)
        let window = VerifyWindow(contentRect: CGRect(x: -20000, y: 0, width: 1440, height: 900),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: RootView(model: model))
        window.makeKeyAndOrderFront(nil)
        window.becomeKey()
        func press(_ characters: String, _ code: UInt16) async {
            for type in [NSEvent.EventType.keyDown, .keyUp] {
                if let event = NSEvent.keyEvent(
                    with: type, location: .zero,
                    // Keyboard asli menandai tombol panah begini.
                    modifierFlags: (123...126).contains(code) ? [.numericPad, .function] : [],
                    timestamp: ProcessInfo.processInfo.systemUptime,
                    windowNumber: window.windowNumber, context: nil, characters: characters,
                    charactersIgnoringModifiers: characters, isARepeat: false, keyCode: code) {
                    window.sendEvent(event)
                }
            }
            try? await Task.sleep(for: .milliseconds(120))
        }
        func openPalette() async {
            model.showsPalette = true
            _ = await wait { window.firstResponder is NSTextView }
            try? await Task.sleep(for: .milliseconds(150))
        }
        _ = await wait { model.attention.count == 4 }

        // Klik mouse di rel pekerjaan QRIS; titiknya dihitung dari kiri atas jendela 1440x900.
        func click(_ x: CGFloat, _ y: CGFloat) async {
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                if let event = NSEvent.mouseEvent(
                    with: type, location: CGPoint(x: x, y: 900 - y), modifierFlags: [],
                    timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                    context: nil, eventNumber: 0, clickCount: 1, pressure: 1) {
                    window.sendEvent(event)
                }
            }
            try? await Task.sleep(for: .milliseconds(900))
        }
        let qris = model.runners[0].id
        model.select(.job(qris))
        try? await Task.sleep(for: .seconds(1))
        await click(841, 148)
        check("klik ubin Ticket yang selesai membuka layarnya", model.openedStageID == "ticket")
        await click(1053, 148)
        check("ubin Test yang belum selesai tidak bisa dibuka", model.openedStageID == "ticket")
        await click(947, 148)
        check("klik ubin aktif kembali ke pekerjaan", model.openedStageID == nil)
        await click(735, 186)
        check("klik nama tahap juga membukanya", model.openedStageID == "desain-ui")
        await press("\u{1B}", 53)
        check("Esc menutup layar tahap", model.openedStageID == nil && model.selection == .job(qris))
        model.select(.ticket(job: qris, id: "T01"))
        model.toggleStage("spec", jobID: qris)
        check("tahap bisa dibuka dari rinci ticket", model.openedStageID == "spec" && model.selectedTicketID == nil)
        model.select(.dashboard)
        check("pindah layar menutup tahap", model.openedStageID == nil)

        // Kanvas desain: klik sungguhan di halaman desain, komentar, lalu revisi.
        let design = model.runners[4]
        model.select(.job(design.id))
        func page(in view: NSView?) -> DesignPage? {
            guard let view else { return nil }
            return view as? DesignPage ?? view.subviews.lazy.compactMap { page(in: $0) }.first
        }
        func evaluate(_ script: String) async -> String? {
            guard let page = page(in: window.contentView) else { return nil }
            return try? await page.callAsyncJavaScript(script, arguments: [:], in: nil,
                                                       contentWorld: DesignWebView.world) as? String
        }
        var ready = false
        for _ in 0..<40 where !ready {
            try? await Task.sleep(for: .milliseconds(100))
            ready = await evaluate("return document.querySelector('.total')?.innerText") == "Rp 85.000"
        }
        check("desain tampil di kanvas", ready)
        check("lebar halaman seperti ponsel", await evaluate("return String(Math.round(innerWidth))") == "390")
        let pinCount = "return String(document.documentElement.lastElementChild.children.length - 1)"
        /// Klik mouse di tengah elemen desain.
        func click(element selector: String) async {
            let script = "const r = document.querySelector('\(selector)').getBoundingClientRect(); return (r.left + r.width / 2) + ' ' + (r.top + r.height / 2)"
            guard let page = page(in: window.contentView), let answer = await evaluate(script) else { return }
            let spot = answer.split(separator: " ").compactMap { Double($0) }.map { $0 * page.pageZoom }
            guard spot.count == 2 else { return }
            let point = page.convert(CGPoint(x: spot[0], y: page.isFlipped ? spot[1] : page.bounds.height - spot[1]), to: nil)
            await click(point.x, 900 - point.y)
        }
        await click(element: ".total")
        check("klik tanpa mode komentar tidak membuat pin", await evaluate(pinCount) == "0")

        // Tema diganti di halaman yang sama, tanpa memuat ulang dan tanpa agent.
        func background() async -> String? { await evaluate("return getComputedStyle(document.body).backgroundColor") }
        let original = await background()
        _ = await evaluate("window.nailMark = 'sama'; return ''")
        design.setTheme(DesignTheme(backdrop: .dark))
        try? await Task.sleep(for: .milliseconds(300))
        check("tema langsung terlihat di kanvas", await background() == "rgb(23, 25, 28)")
        design.setTheme(.original)
        try? await Task.sleep(for: .milliseconds(300))
        let restored = await background()
        check("tema asli bisa dikembalikan", original != nil && restored == original)
        check("ganti tema tidak memuat ulang halaman", await evaluate("return window.nailMark ?? 'baru'") == "sama")
        await click(1002, 458)
        await click(element: ".total")
        check("klik elemen dalam mode komentar memasang pin", await evaluate(pinCount) == "1")
        check("isian komentar langsung fokus", window.firstResponder is NSTextView)
        for letter in "besar" { await press(String(letter), 0) }
        await press("\r", 36)
        let saved = design.designComments["desain-ui"]?.first
        check("Return menyimpan komentar pada elemennya", saved?.text == "besar" && saved?.label == "Teks: Rp 85.000")
        await click(1211, 490)
        _ = await wait { design.job.stageStatus["desain-ui"] == .waitingOwner }
        try? await Task.sleep(for: .milliseconds(700))
        check("Minta revisi mengirim komentar dan menerima desain baru",
              design.designComments["desain-ui"]?.first?.resolved == true
              && design.job.designs["desain-ui"] == model.runners[0].job.designs["desain-ui"])
        check("kanvas memuat desain baru tanpa pin lama", await evaluate("return getComputedStyle(document.querySelector('.action')).color") == "rgb(28, 28, 26)")
        check("pin komentar selesai hilang", await evaluate(pinCount) == "0")

        // Peta ticket: pilih kartu, tulis komentar, lalu minta revisi dengan klik sungguhan.
        model.decide(.approve(stageID: "desain-ui"), on: design)
        _ = await wait { design.job.stageStatus["ticket"] == .waitingOwner }
        try? await Task.sleep(for: .seconds(1))
        await click(1021, 491)
        func field(in view: NSView?) -> NSTextField? {
            guard let view else { return nil }
            if let field = view as? NSTextField, field.isEditable { return field }
            return view.subviews.lazy.compactMap { field(in: $0) }.first
        }
        /// Gulung sampai bawah, supaya isian dan tombolnya terlihat.
        func showField() async {
            guard let area = field(in: window.contentView) else { return }
            var outer: NSScrollView? = area.enclosingScrollView
            while let next = outer?.superview?.enclosingScrollView { outer = next }
            if let outer, let content = outer.documentView {
                let bottom = content.isFlipped ? content.bounds.height - outer.contentView.bounds.height : 0
                outer.contentView.scroll(to: CGPoint(x: 0, y: bottom))
                outer.reflectScrolledClipView(outer.contentView)
            }
            try? await Task.sleep(for: .milliseconds(400))
        }
        await showField()
        func fieldSpot() -> CGPoint {
            guard let area = field(in: window.contentView) else { return .zero }
            let box = area.convert(area.bounds, to: nil)
            return CGPoint(x: box.minX, y: 900 - box.minY)
        }
        await click(fieldSpot().x + 40, fieldSpot().y - 8)
        for letter in "struk" { await press(String(letter), 0) }
        await press("\r", 36)
        try? await Task.sleep(for: .milliseconds(400))
        check("komentar tersimpan pada ticket yang diklik",
              design.ticketComments.map(\.ticketID) == ["T02"] && design.ticketComments.first?.text == "struk")
        check("bilah keputusan mengingatkan komentar yang belum dikirim",
              design.caption(for: .approve(stageID: "ticket")).hasPrefix("Masih ada 1 komentar"))
        await click(fieldSpot().x + 60, fieldSpot().y + 106)
        _ = await wait { design.ticketComments.first?.resolved == true }
        check("Minta revisi menghasilkan rencana ticket baru",
              design.ticketComments.first?.resolved == true && design.job.stageStatus["ticket"] == .waitingOwner
              && design.job.tickets.first { $0.id == "T02" }?.doneWhen.last == "struk")

        // Layar Spec: pilih poin, tulis komentar, lalu minta revisi.
        let report = model.runners[1]
        // Kartu pertanyaan: pilih, ketik sendiri, pilih lagi, lalu kirim dengan klik sungguhan.
        // Lewat Dashboard, supaya halamannya tidak lagi tergulung dari pemeriksaan sebelumnya.
        model.select(.dashboard)
        try? await Task.sleep(for: .milliseconds(900))
        model.select(.job(report.id))
        try? await Task.sleep(for: .seconds(1))
        let asked = report.questions["grill"] ?? []
        func picked() -> QuestionAnswer? { model.answers(to: asked, jobID: report.id, stageID: "grill")[0] }
        check("bilah Lanjut mengingatkan pertanyaan yang belum dijawab",
              report.caption(for: .proceed(stageID: "grill")).hasPrefix("Masih ada pertanyaan"))
        await click(1250, 764)
        check("Kirim jawaban terkunci sebelum ada jawaban", report.questions["grill"]?.count == 1)
        await click(916, 462)
        check("klik pilihan menjawab pertanyaan", picked() == .option("Tetap mencatat, dikirim nanti"))
        await press("5", 23)
        try? await Task.sleep(for: .milliseconds(500))
        for letter in "kas" { await press(String(letter), 0) }
        check("mengetik sendiri melepas pilihan", picked() == .own("kas"))
        await click(916, 555)
        check("memilih lagi mengganti teks sendiri", picked() == .option("Hanya melihat data"))
        model.select(.dashboard)
        model.select(.job(report.id))
        try? await Task.sleep(for: .seconds(1))
        check("pilihan tidak hilang saat pindah layar", picked() == .option("Hanya melihat data"))
        await press("\r", 36)
        _ = await wait { !report.thinking.contains("grill") }
        check("Kirim jawaban mengirim pertanyaan beserta jawabannya dan menutup kartu",
              report.chats["grill"]?.last(where: \.fromOwner)?.text == "\(asked[0].text)\nHanya melihat data"
              && report.questions["grill"] == nil && picked() == nil)
        report.acceptConversation(stageID: "grill")
        model.select(.job(report.id))
        _ = await wait { report.job.stageStatus["spec"] == .waitingOwner }
        try? await Task.sleep(for: .seconds(1))
        await click(764, 635)
        await showField()
        await click(fieldSpot().x + 40, fieldSpot().y - 8)
        for letter in "struk" { await press(String(letter), 0) }
        await press("\r", 36)
        try? await Task.sleep(for: .milliseconds(400))
        check("komentar tersimpan pada poin yang diklik",
              report.documentComments["spec"]?.map(\.section) == ["S2 Bayar dengan QRIS"])
        await showField()
        await click(fieldSpot().x + 60, fieldSpot().y + 106)
        _ = await wait { report.documentComments["spec"]?.first?.resolved == true }
        check("Minta revisi menghasilkan spec baru",
              report.documentComments["spec"]?.first?.resolved == true && report.job.stageStatus["spec"] == .waitingOwner
              && SpecDocument(report.job.documents["spec"] ?? "")?.points[1].doneWhen.last == "struk")

        // Papan ide: pertanyaan satu per satu, lalu koreksi asumsi yang membawa jawabannya.
        let idea = model.startJob(project: "toko", title: "Ide kasir", request: "Ide kasir",
                                  workflow: Workflow.builtIns[0])
        _ = await wait { idea.questions["brainstorm"] != nil }
        model.select(.dashboard)
        try? await Task.sleep(for: .milliseconds(900))
        model.select(.job(idea.id))
        try? await Task.sleep(for: .seconds(1))
        let ideas = idea.questions["brainstorm"] ?? []
        func chosen() -> [Int: QuestionAnswer] { model.answers(to: ideas, jobID: idea.id, stageID: "brainstorm") }
        await press("2", 19)
        await press("\r", 36)
        try? await Task.sleep(for: .seconds(1))
        await press("4", 21)
        try? await Task.sleep(for: .milliseconds(600))
        check("Berikutnya membuka pertanyaan kedua tanpa mengirim",
              chosen() == [0: .option("Kasir"), 1: .option("Terserah agent")] && idea.questions["brainstorm"] == ideas)
        let assumed = IdeaBoard(idea.drafts["brainstorm"] ?? "")?.assumptions ?? []
        await showField()
        await click(1134, 678)
        await showField()
        await click(1351, 397)
        for letter in "dua" { await press(String(letter), 0) }
        await press("\r", 36)
        _ = await wait { !idea.thinking.contains("brainstorm") && idea.questions["brainstorm"] == nil }
        check("Koreksi mengirim asumsi yang benar beserta jawaban yang sudah dipilih",
              ideas.count == 3 && assumed.count == 2 && idea.chats["brainstorm"]?.last(where: \.fromOwner)?.text == correctionReply(
                to: assumed[0], correction: "dua", questions: ideas,
                answers: [0: .option("Kasir"), 1: .option("Terserah agent")]) && chosen().isEmpty)
        let corrected = IdeaBoard(idea.drafts["brainstorm"] ?? "")
        check("asumsi yang dikoreksi pindah ke keputusan",
              corrected?.decisions.last == "dua" && corrected?.assumptions == Array(assumed.dropFirst()))

        // Stitch hanya dipakai pekerjaan baru, dan hanya setelah pemilik menyalakannya.
        func designAgent() -> AgentID? { model.workflows.first { $0.id == "fitur-baru" }?.stage(Stage.designID)?.agent }
        check("Stitch mati sebelum dinyalakan", designAgent() == .claude)
        model.setUsesStitch(true)
        check("sakelar Stitch mengubah Desain UI di pustaka alur", designAgent() == .stitch)
        check("pekerjaan contoh tetap tanpa Stitch", model.runners.allSatisfy { $0.job.workflow.stage(Stage.designID)?.agent != .stitch })
        model.setUsesStitch(false)
        check("sakelar mati mengembalikan agent", designAgent() == .claude)
        check("kunci dengan spasi atau tanda kutip ditolak",
              !StitchKey.isValid("abc\" -s lain -w 12345678901") && StitchKey.isValid(String(repeating: "aZ9-_", count: 8)))

        // HTML dari agent tidak boleh menjalankan skrip, membuka jaringan, atau pindah halaman.
        let hostile = NSWindow(contentRect: CGRect(x: -20000, y: 0, width: 390, height: 600),
                               styleMask: .borderless, backing: .buffered, defer: false)
        hostile.isReleasedWhenClosed = false
        hostile.contentView = NSHostingView(rootView: DesignWebView(html: """
            <!DOCTYPE html><html><head><meta http-equiv="refresh" content="0;url=http://127.0.0.1:8765/pindah">
            <link rel="stylesheet" href="http://127.0.0.1:8765/gaya.css"></head>
            <body><p id="aman">aman</p><img src="http://127.0.0.1:8765/gambar.png">
            <script>document.getElementById('aman').innerText = 'bocor'</script></body></html>
            """, pageWidth: 390, picking: false, pins: []) { _, _ in })
        hostile.orderFrontRegardless()
        try? await Task.sleep(for: .seconds(1.5))
        let safe = try? await page(in: hostile.contentView)?.callAsyncJavaScript(
            "return document.getElementById('aman')?.innerText", arguments: [:], in: nil,
            contentWorld: DesignWebView.world) as? String
        check("skrip dan pindah halaman di desain diblokir", safe == "aman")
        hostile.close()
        model.select(.dashboard)

        await openPalette()
        check("isian pencarian langsung fokus", window.firstResponder is NSTextView)
        for letter in "buka" { await press(String(letter), 0) }
        await press("\u{F701}", 125) // turun ke Buka Linimasa
        await press("\r", 36)
        check("ketik, panah turun, Return membuka Linimasa", model.selection == .timeline && !model.showsPalette)
        await openPalette()
        for letter in "buka" { await press(String(letter), 0) }
        await press("\u{F700}", 126) // naik dari atas ke paling bawah
        await press("\r", 36)
        check("panah naik berputar ke Jadwal", model.selection == .schedule)
        await openPalette()
        await press("\u{1B}", 53)
        check("Esc menutup tanpa pindah layar", !model.showsPalette && model.selection == .schedule)

        await openPalette()
        for letter in "setting" { await press(String(letter), 0) }
        await press("\r", 36)
        check("pencarian cepat membuka Setting", model.selection == .settings && !model.showsPalette)
        model.select(.dashboard)
        model.showsPalette = true
        model.openSettings()
        check("openSettings() menutup pencarian dan membuka Setting", model.selection == .settings && !model.showsPalette)
        let editing = AppModel(selection: .workflows)
        editing.editorHasUnsaved = { true }
        editing.openSettings()
        check("alur belum disimpan ditanya dulu", editing.selection == .workflows && editing.showsDiscardPrompt)

        model.prepareSchedule(project: "toko", title: "Promo", request: "Promo", workflow: Workflow.builtIns[2])
        let job = model.runners[model.runners.count - 1]
        check("pekerjaan terjadwal belum dimulai dan sudah terpilih",
              !job.job.hasStarted && model.schedulables.map(\.id) == Array(model.schedulePicks))
        let at = Date().addingTimeInterval(600)
        model.schedule(model.schedulables, at: at)
        check("Mac ditahan tetap bangun", model.sleepBlocker != nil)
        model.runDueSchedules(now: at.addingTimeInterval(-1))
        check("belum waktunya, belum jalan", !job.job.hasStarted && model.scheduled.count == 1)
        model.cancelSchedule(model.scheduled[0])
        check("jadwal dibatalkan, Mac boleh tidur", model.scheduled.isEmpty && model.sleepBlocker == nil)
        model.toasts.last?.action()
        check("Urungkan mengembalikan jadwal", model.scheduled.count == 1)

        model.leave(at: Date().addingTimeInterval(-300))
        model.runDueSchedules(now: at.addingTimeInterval(1))
        check("waktunya tiba, pekerjaan dimulai", job.job.hasStarted && model.scheduled.isEmpty)
        let finished = await wait { job.job.phase == .readyToMerge }
        model.comeBack()
        check("pekerjaan terjadwal selesai sendiri", finished)
        check("ringkasan memuat hasilnya", model.away != nil && model.awayItems.contains { $0.detail.hasPrefix("Promo") })
        _ = await wait { model.runDueSchedules(); return model.sleepBlocker == nil }
        check("Mac boleh tidur setelah selesai", model.sleepBlocker == nil)
        check("toast paling banyak tiga", model.toasts.count <= 3)
        // Nama berupa path: berkasnya jatuh di folder sementara, bukan di ~/Library/Preferences.
        let suite = FileManager.default.temporaryDirectory.appending(path: "nail-periksa-\(UUID().uuidString)").path
        let store = UserDefaults(suiteName: suite)!
        defer {
            store.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(atPath: suite + ".plist")
        }
        let busy = AppModel.demo(speed: 30, defaults: store)
        _ = await wait { !busy.liveRuns.isEmpty }
        busy.updateSleep()
        check("agent bekerja menahan Mac tanpa jadwal", busy.sleepBlocker != nil)
        busy.setKeepsAwake(false)
        check("sakelar mati melepas Mac", busy.sleepBlocker == nil)
        for limit in 1...12 { busy.setAgentLimit(limit) }
        try? await Task.sleep(for: .milliseconds(100))
        let applied = await busy.slots.limit
        check("batas yang ditekan cepat berakhir di angka terakhir", applied == 8 && busy.settings.agentLimit == 8)
        check("setelan kembali setelah app dibuka lagi",
              AppModel.demo(speed: 0, defaults: store).settings == AppSettings(agentLimit: 8, keepsAwake: false))
        busy.setAppearance(.dark)
        check("tampilan gelap langsung berlaku dan tersimpan", NSApp.appearance?.name == .darkAqua
              && AppSettings(from: store).appearance == .dark)
        busy.setAppearance(.system)
        check("tampilan Sistem kembali mengikuti Mac", NSApp.appearance == nil)

        await ProjectCheck.offline(check)
        await ProjectCheck.storage(check)
        await ProjectCheck.develop(check)

        // Lompatan panjang di strip (Dashboard ke Setting) dan sebaliknya.
        let top = CGRect(x: 14, y: 132, width: 44, height: 44), bottom = CGRect(x: 14, y: 826, width: 44, height: 44)
        for (name, from, to) in [("turun", top, bottom), ("naik", bottom, top)] {
            let sign: CGFloat = to.minY > from.minY ? 1 : -1
            var shortest = CGFloat.infinity, past = -CGFloat.infinity
            for step in 0...200 {
                let r = LiquidSpan(from: from, to: to, axis: .vertical, radius: 22, progress: Double(step) / 200).current()
                shortest = min(shortest, r.height)
                past = max(past, sign * (r.minY - to.minY), sign * (r.maxY - to.maxY))
            }
            print(String(format: "      %@: panjang terpendek %.1f, lewat tujuan %.1f", name, shortest, past))
            check("penanda \(name) jauh tidak gepeng dan tidak keluar kapsul", shortest >= 28 && past <= 8.01)
        }
        // Lompatan pendek tetap persis pegasnya, tanpa batas.
        let near = top.offsetBy(dx: 0, dy: 50)
        var drift: CGFloat = 0
        for step in 0..<200 {
            let progress = Double(step) / 200, t = progress * LiquidSpan.duration
            let lead = Liquid.spring(t, response: 0.30, damping: 0.72)
            let trail = Liquid.spring(t - 0.07, response: 0.46, damping: 0.62)
            let hi = Liquid.mix(top.maxY, near.maxY, lead)
            let lo = min(Liquid.mix(top.minY, near.minY, trail), hi - 8)
            let r = LiquidSpan(from: top, to: near, axis: .vertical, radius: 22, progress: progress).current()
            drift = max(drift, abs(r.minY - lo), abs(r.maxY - hi), abs(r.minX - top.minX), abs(r.width - top.width))
        }
        check("penanda jarak dekat memantul seperti pegasnya", drift < 0.01)

        window.close()
        return failures == 0 ? 0 : 1
    }

    /// Mencetak keadaan ticket dari app yang sedang berjalan, lalu menutup app.
    /// Dipakai untuk membuktikan Task contoh berjalan di RunLoop app, bukan hanya di `--demo-verify`.
    static func watch(_ model: AppModel) async {
        let seconds = logSeconds
        guard seconds > 0 else { return }
        print("LOG app berjalan: menunggu \(Int(seconds)) detik")
        let deadline = Date().addingTimeInterval(seconds)
        var last = ""
        while Date() < deadline {
            try? await Task.sleep(for: .milliseconds(300))
            let now = model.runners.map { runner in
                "\(runner.job.title): " + runner.job.tickets.map {
                    "\($0.id)=\($0.statusLabel(in: runner.job.workflow))"
                }.joined(separator: ", ")
            }.joined(separator: " | ")
            if now != last {
                last = now
                print("LOG \(now)")
            }
        }
        print("LOG selesai: \(last)")
        NSApplication.shared.terminate(nil)
    }

    /// Menunggu sampai keadaannya berubah, paling lama `seconds` detik.
    private static func wait(_ seconds: Double = 5, until: () -> Bool) async -> Bool {
        let deadline = Date().addingTimeInterval(seconds)
        while Date() < deadline {
            if until() { return true }
            try? await Task.sleep(for: .milliseconds(10))
        }
        return false
    }
}
