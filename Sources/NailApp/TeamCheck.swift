import AppKit
import NailCore
import SwiftUI

/// Memeriksa layar Tim di jendela yang benar-benar menerima klik dan tombol: `--team-verify <folder foto>`.
/// Tidak menyentuh data pemilik, layar aktif, atau kuota.
@MainActor
enum TeamCheck {
    private final class KeyWindow: NSWindow {
        override var canBecomeKey: Bool { true }
        override var isKeyWindow: Bool { true }
    }

    static func run(photos: URL) async -> Int32 {
        var failures = 0
        func check(_ name: String, _ passed: Bool) {
            print("\(passed ? "LULUS" : "GAGAL") \(name)")
            if !passed { failures += 1 }
        }
        let model = AppModel.demo(speed: 0)
        let size = CGSize(width: 1440, height: 1000)
        let window = KeyWindow(contentRect: CGRect(origin: CGPoint(x: -20000, y: 0), size: size), styleMask: .borderless,
                               backing: .buffered, defer: false)
        let view = NSHostingView(rootView: RootView(model: model).background(Theme.base).foregroundStyle(Theme.text))
        window.contentView = view
        window.orderFrontRegardless()
        window.makeKey()
        try? FileManager.default.createDirectory(at: photos, withIntermediateDirectories: true)

        func wait(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds)) }
        func press(_ text: String, code: UInt16 = 0, _ flags: NSEvent.ModifierFlags = []) async {
            for kind in [NSEvent.EventType.keyDown, .keyUp] {
                if let event = NSEvent.keyEvent(with: kind, location: .zero, modifierFlags: flags, timestamp: ProcessInfo.processInfo.systemUptime,
                                                windowNumber: window.windowNumber, context: nil, characters: text,
                                                charactersIgnoringModifiers: text, isARepeat: false, keyCode: code) {
                    window.sendEvent(event)
                }
            }
            await wait(0.08)
        }
        func type(_ text: String) async { for letter in text { await press(String(letter)) } }
        /// `x` dan `y` dari kiri atas jendela.
        func click(_ x: Double, _ y: Double) async {
            for kind in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                if let event = NSEvent.mouseEvent(with: kind, location: CGPoint(x: x, y: size.height - y), modifierFlags: [],
                                                  timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                                                  context: nil, eventNumber: 0, clickCount: 1, pressure: 1) {
                    window.sendEvent(event)
                }
            }
            await wait(0.5)
        }
        func photograph(_ name: String) {
            guard let image = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
            view.cacheDisplay(in: view.bounds, to: image)
            try? image.representation(using: .png, properties: [:])?.write(to: photos.appending(path: "\(name).png"))
        }
        func all<V: NSView>(_ kind: V.Type, in view: NSView) -> [V] {
            ((view as? V).map { [$0] } ?? []) + view.subviews.flatMap { all(kind, in: $0) }
        }
        /// Isian teks dari atas ke bawah: nama, cara kerja, lalu nama model kalau ada.
        func fields() -> [String] {
            all(NSTextField.self, in: view).filter(\.isEditable)
                .sorted { $0.convert($0.bounds, to: nil).maxY > $1.convert($1.bounds, to: nil).maxY }.map(\.stringValue)
        }
        func row(_ index: Int) async { await click(380, 172 + 64 * Double(index)) }
        func role(_ id: String) -> Role? { model.team.first { $0.id == id } }

        model.select(.team)
        await wait(1.5)
        photograph("awal")
        await row(4)
        photograph("qa")
        check("klik memilih peran", fields().first == "QA")
        await press("\u{F700}", code: 126, [.function, .numericPad])
        check("panah atas memindahkan pilihan", fields().first == "Developer")
        await press("\u{F701}", code: 125, [.function, .numericPad])
        check("panah bawah memindahkan pilihan", fields().first == "QA")

        let way = role("qa")?.way ?? ""
        await click(1000, 250)
        window.firstResponder?.tryToPerform(#selector(NSText.moveToEndOfDocument(_:)), with: nil)
        await type(" Uji.")
        check("cara kerja yang diketik langsung berlaku", role("qa")?.way == way + " Uji.")
        photograph("diubah")

        let name = all(NSTextField.self, in: view).first { $0.isEditable && $0.stringValue == "QA" }
        check("isian nama bisa diketik", name.map { window.makeFirstResponder($0) } == true)
        await wait(0.2)
        window.firstResponder?.tryToPerform(#selector(NSText.selectAll(_:)), with: nil)
        await type("pm")
        await wait(0.3)
        photograph("nama-kembar")
        check("nama kembar ditolak dan nama lama bertahan", role("qa")?.name == "QA" && fields().first == "pm")
        await row(0)
        check("pindah peran membawa isinya", fields().first == "PM")

        await click(1330, 47)
        check("Tambah peran memilih peran baru", model.team.count == 6 && fields().first == "Peran baru")
        photograph("peran-baru")
        await row(4)
        model.resetRole("qa")
        await wait(0.3)

        let before = all(NSScrollView.self, in: view).compactMap { $0.documentView?.frame.height }.max() ?? 0
        if var long = role("qa") { long.way = String(repeating: "panjang ", count: 625); model.updateRole(long) }
        await wait(0.5)
        let after = all(NSScrollView.self, in: view).compactMap { $0.documentView?.frame.height }.max() ?? 0
        photograph("cara-kerja-panjang")
        check("cara kerja 5.000 huruf tidak mendorong tombol jauh ke bawah", role("qa")?.way.count == 5000 && after - before < 250)
        model.resetRole("qa")
        await wait(0.5)
        photograph("sebelum-hapus")

        // Tahap pertama QA: Test di Fitur baru.
        await click(728, 500)
        await wait(1)
        photograph("alur")
        check("menekan tahap membuka Alur", model.selection == .workflows)
        check("tahapnya langsung terpilih", fields().first == "Test")
        model.select(.team)
        await wait(1)
        await row(4)
        await click(600, 655)
        await wait(0.8)
        let sheet = window.attachedSheet
        check("Hapus peran meminta konfirmasi dan belum menghapus", sheet != nil && role("qa") != nil)
        let buttons = sheet?.contentView.map { all(NSButton.self, in: $0) } ?? []
        buttons.first { $0.title == "Hapus peran" }?.performClick(nil)
        await wait(0.8)
        check("peran terhapus setelah dikonfirmasi", role("qa") == nil)
        photograph("terhapus")
        model.toasts.last?.action()
        await wait(0.5)
        check("Urungkan mengembalikan ke tempatnya", model.team.firstIndex { $0.id == "qa" } == 4 && model.heldStages("qa").count == 3)
        print(failures == 0 ? "Semua pemeriksaan tim lulus." : "\(failures) pemeriksaan gagal.")
        return failures == 0 ? 0 : 1
    }
}
