import AppKit
import NailCore
import SwiftUI

/// Memeriksa pohon keputusan di jendela yang benar-benar menerima tombol, dengan agent palsu:
/// `--tree-verify <folder foto>`. Tidak menyentuh data pemilik, layar aktif, atau kuota.
@MainActor
enum TreeCheck {
    /// Jendela di luar layar tetap menerima tombol tanpa mengambil fokus dari app lain.
    private final class KeyWindow: NSWindow {
        override var canBecomeKey: Bool { true }
        override var isKeyWindow: Bool { true }
    }

    @Observable final class Activity { var isActive = true }

    /// Nail di depan atau di belakang app lain, tanpa benar-benar mengambil fokus.
    private struct Stage: View {
        let model: AppModel
        let activity: Activity
        var body: some View {
            RootView(model: model).background(Theme.base).foregroundStyle(Theme.text)
                .environment(\.appearsActive, activity.isActive)
        }
    }

    private static let asked = [
        AgentQuestion("Siapa pemakainya?", why: "Menentukan layar.", options: ["Kasir", "Pemilik"],
                      effects: ["Kasir": ["Layar kasir dulu", "Pemilik menyusul"], "Pemilik": ["Rekap dulu"]]),
        AgentQuestion("Berapa kasirnya?", options: ["Satu", "Dua"], effects: ["Satu": ["Tanpa akun"]]),
        AgentQuestion("Dari mana datanya?", options: ["Diketik", "Impor"]),
    ]

    static func run(photos: URL) async -> Int32 {
        var failures = 0
        func check(_ name: String, _ passed: Bool) {
            print("\(passed ? "LULUS" : "GAGAL") \(name)")
            if !passed { failures += 1 }
        }
        let questions = asked, late = [AgentQuestion("Kapan dipakai?", options: ["Besok", "Lusa"])]
        let adapter = FakeAdapter { request in
            [.init(event: .activity("Membaca README.md")),
             .init(delay: .milliseconds(request.message == nil ? 50 : 1500), event: .finished(.conversation(
                 reply: "Baik.", draft: "## Keputusan\n- Kasir\n## Asumsi\n- **Satu toko:** tanpa cabang",
                 questions: request.message == nil ? questions : request.message?.hasPrefix("Siapa") == true ? late : [])))]
        }
        let job = Job(project: "toko", title: "Uji", request: "Uji", workflow: Workflow.builtIns[0])
        let runner = JobRunner(job: job, adapters: [.claude: adapter], slots: AgentSlots(), operations: FakeOperations())
        let model = AppModel(runners: [runner]), stage = "brainstorm"
        let activity = Activity()
        let size = CGSize(width: 1440, height: 1000)
        let window = KeyWindow(contentRect: CGRect(origin: CGPoint(x: -20000, y: 0), size: size), styleMask: .borderless,
                               backing: .buffered, defer: false)
        let view = NSHostingView(rootView: Stage(model: model, activity: activity))
        window.contentView = view
        window.orderFrontRegardless()
        window.makeKey()
        try? FileManager.default.createDirectory(at: photos, withIntermediateDirectories: true)

        func wait(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds)) }
        func until(_ condition: () -> Bool) async {
            for _ in 0..<200 where !condition() { await wait(0.03) }
        }
        func press(_ text: String, code: UInt16 = 0) async {
            for kind in [NSEvent.EventType.keyDown, .keyUp] {
                if let event = NSEvent.keyEvent(with: kind, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                                windowNumber: window.windowNumber, context: nil, characters: text,
                                                charactersIgnoringModifiers: text, isARepeat: false, keyCode: code) {
                    window.sendEvent(event)
                }
            }
            await wait(0.08)
        }
        /// `x` dan `y` dari kiri atas jendela.
        func click(x: Double, y: Double) async {
            for kind in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                if let event = NSEvent.mouseEvent(with: kind, location: CGPoint(x: x, y: size.height - y), modifierFlags: [],
                                                  timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                                                  context: nil, eventNumber: 0, clickCount: 1, pressure: 1) {
                    window.sendEvent(event)
                }
            }
            await wait(0.4)
        }
        func type(_ text: String) async { for letter in text { await press(String(letter)) } }
        func enter() async { await press("\r", code: 36) }
        func photograph(_ name: String) {
            guard let image = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
            view.cacheDisplay(in: view.bounds, to: image)
            try? image.representation(using: .png, properties: [:])?.write(to: photos.appending(path: "\(name).png"))
        }
        /// Satu foto butuh sekitar satu detik, jadi tiap saat gerakannya difoto dari gerakan yang diulang.
        func film(_ name: String, at moments: [Double], start: () async -> Void) async {
            for moment in moments {
                await start()
                await wait(moment)
                photograph("\(name)-\(Int(moment * 1000))")
            }
        }
        var answers: [Int: QuestionAnswer] { model.answers(to: asked, jobID: runner.id, stageID: stage) }

        runner.send(.start)
        await until { runner.questions[stage] != nil }
        await wait(1)
        photograph("kosong")
        await click(x: 950, y: 545)
        check("klik memilih cabang", answers == [0: .option("Pemilik")])
        await press("2")
        check("angka berlaku setelah klik", answers.isEmpty)
        await press("2")
        check("angka memilih cabang", answers == [0: .option("Pemilik")])
        await press("2")
        check("angka yang sama melepasnya", answers.isEmpty)
        await press("9")
        check("angka tanpa cabang diabaikan", answers.isEmpty)
        await film("pilih", at: [0, 0.1, 0.25]) {
            if !answers.isEmpty { await press("1") }
            await wait(0.6)
            await press("1")
        }
        await film("ganti", at: [0.05, 0.15, 0.3, 0.42, 0.55]) {
            model.select(.dashboard)
            await wait(0.8)
            model.select(.job(runner.id))
            await wait(1)
            // Dibuka di pertanyaan kedua, karena yang pertama sudah dijawab.
            await enter()
        }
        model.select(.dashboard)
        await wait(0.8)
        model.select(.job(runner.id))
        await wait(1)
        check("berpindah pertanyaan tidak mengirim", runner.questions[stage] != nil)
        await press("4")
        await wait(0.3)
        await type("3 kasir")
        check("angka di Tulis sendiri menjadi teks", answers == [0: .option("Kasir"), 1: .own("3 kasir")])
        model.select(.dashboard)
        await wait(1)
        model.select(.job(runner.id))
        await wait(1)
        check("jawaban bertahan setelah pindah layar", answers == [0: .option("Kasir"), 1: .own("3 kasir")])
        await press("2")
        check("dibuka di pertanyaan yang belum dijawab", answers == [0: .option("Kasir"), 1: .own("3 kasir"), 2: .option("Impor")])
        photograph("sebelum-kirim")
        await enter()
        await until { runner.thinking.contains(stage) }
        check("Return di pertanyaan terakhir mengirim semuanya", runner.chats[stage]?.last?.text
              == "Siapa pemakainya?\nKasir\n\nBerapa kasirnya?\n3 kasir\n\nDari mana datanya?\nImpor")
        await wait(0.6)
        photograph("bekerja")
        await press("1")
        check("pohon terkunci selama agent bekerja", model.answers(to: late, jobID: runner.id, stageID: stage).isEmpty)

        model.showsChat = true
        model.setText("Pesan yang", jobID: runner.id, stageID: stage)
        func editor(_ view: NSView) -> NSTextView? {
            (view as? NSTextView).flatMap { $0.string == "Pesan yang" ? $0 : nil } ?? view.subviews.lazy.compactMap { editor($0) }.first
        }
        await wait(0.3)
        check("kotak pesan bisa diketik", editor(view).map { window.makeFirstResponder($0) } == true)
        editor(view)?.moveToEndOfDocument(nil)
        await until { runner.questions[stage] != nil }
        await wait(1)
        await type(" 1 belum")
        check("balasan baru tidak mengambil kursor atau menghapus pesan", model.text(for: runner.id, stageID: stage) == "Pesan yang 1 belum")
        check("angka di kotak pesan tidak memilih cabang", model.answers(to: late, jobID: runner.id, stageID: stage).isEmpty)
        check("percakapan tetap terbuka", model.showsChat)
        photograph("percakapan")
        await click(x: 700, y: 935)
        check("klik di kotak pesan tidak menutup percakapan", model.showsChat)
        await press("\u{1B}", code: 53)
        await wait(0.6)
        check("Escape menutup percakapan", !model.showsChat)

        // Peta ide: agent tidak bertanya lagi, lalu asumsinya dibuka dan dikoreksi.
        model.setAnswers([0: .option("Besok")], to: late, jobID: runner.id, stageID: stage)
        model.setText("", jobID: runner.id, stageID: stage)
        runner.say("Sudah cukup", stageID: stage)
        await until { runner.thinking.contains(stage) }
        await until { !runner.thinking.contains(stage) }
        await wait(1.2)
        photograph("peta")
        await click(x: 1190, y: 500)
        photograph("peta-dibuka")
        await click(x: 1350, y: 496)
        await wait(0.5)
        await type("2 toko")
        photograph("peta-koreksi")
        let key = "\(stage)/asumsi/**Satu toko:** tanpa cabang"
        check("Koreksi langsung bisa diketik, termasuk angka", model.text(for: runner.id, stageID: key) == "2 toko")
        model.select(.dashboard)
        await wait(1)
        model.select(.job(runner.id))
        await wait(1.2)
        check("koreksi yang belum dikirim bertahan", model.text(for: runner.id, stageID: key) == "2 toko")
        await click(x: 1350, y: 496)
        await wait(0.5)
        await enter()
        check("koreksi mengutip bunyi asli asumsinya",
              runner.chats[stage]?.last(where: \.fromOwner)?.text == "Koreksi asumsi \"**Satu toko:** tanpa cabang\": 2 toko")
        await until { !runner.thinking.contains(stage) }
        await wait(1.2)

        let before = processorTime()
        await wait(6)
        print(String(format: "CPU peta yang diam: %.1f%%", (processorTime() - before) / 6 * 100))
        activity.isActive = false
        await wait(3)
        let behind = processorTime()
        await wait(6)
        print(String(format: "CPU peta di belakang app lain: %.1f%%", (processorTime() - behind) / 6 * 100))
        activity.isActive = true
        model.select(.dashboard)
        await wait(3)
        let dashboard = processorTime()
        await wait(6)
        print(String(format: "CPU dashboard: %.1f%%", (processorTime() - dashboard) / 6 * 100))
        return failures == 0 ? 0 : 1
    }

    private static func processorTime() -> Double {
        var usage = rusage()
        getrusage(RUSAGE_SELF, &usage)
        func seconds(_ time: timeval) -> Double { Double(time.tv_sec) + Double(time.tv_usec) / 1e6 }
        return seconds(usage.ru_utime) + seconds(usage.ru_stime)
    }
}
