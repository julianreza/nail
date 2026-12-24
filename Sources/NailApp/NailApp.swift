import AppKit
import NailCore
import SwiftUI

@main
@MainActor
enum Main {
    static func main() {
        let arguments = CommandLine.arguments
        if let flag = arguments.firstIndex(of: "--snapshot"), arguments.indices.contains(flag + 1) {
            // Argumen kedua yang opsional menyaring nama foto, mis. `--snapshot shots kit-dasar`.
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
        if let flag = arguments.firstIndex(of: "--demo-log"), arguments.indices.contains(flag + 1) {
            DemoRun.logSeconds = Double(arguments[flag + 1]) ?? 6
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
        // Bukan async: SwiftUI harus menjalankan app dengan RunLoop biasa, supaya Task
        // dari pekerjaan contoh benar-benar dieksekusi seperti di app yang dibuka pemilik.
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
    /// Pekerjaan contoh berjalan sendiri dengan jeda, supaya rel dan tombolnya bisa dicoba.
    @State private var model: AppModel

    init() {
        // 2,4 detik per langkah: lebih lama dari gerakan rel (450 ms), jadi setiap
        // perpindahan tahap sempat terlihat dan tidak terpotong yang berikutnya.
        // `--demo-log` adalah pemeriksaan, jadi tidak menyentuh setelan pemilik.
        let model = AppModel.demo(speed: 6, defaults: DemoRun.logSeconds > 0 ? nil : .standard)
        // Pemilik mulai dari gambaran seluruhnya, bukan dari satu pekerjaan.
        model.select(.dashboard)
        _model = State(initialValue: model)
        model.startAppDuties()
    }

    var body: some Scene {
        Window("Nail", id: "utama") {
            RootView(model: model, splash: true)
                .frame(minWidth: 1000, minHeight: 640)
                // `--demo-log` mencetak gerak ticket dari app yang benar-benar berjalan.
                .task { await DemoRun.watch(model) }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1440, height: 900)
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

        Window("Tentang Nail", id: "tentang") {
            NoticesView().frame(minWidth: 520, minHeight: 420)
        }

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
                    answers.append("\(permission.ticketID) \(permission.command)")
                    print("Izin: \(permission.ticketID) minta \(permission.command) → \(answer)")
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
        let model = AppModel.demo(speed: 0)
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
        _ = await wait { model.attention.count == 3 }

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
