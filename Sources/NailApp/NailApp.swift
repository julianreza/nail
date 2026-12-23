import AppKit
import SwiftUI

@main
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
        NailApp.main()
    }
}

struct NailApp: App {
    var body: some Scene {
        // Jendela utama masih menampilkan galeri komponen; Task 8 menggantinya dengan
        // kerangka app, dan galeri tetap bisa dibuka dari menu Jendela.
        Window("Nail", id: "utama") {
            KitGallery().frame(minWidth: 1000, minHeight: 640)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1440, height: 900)
        .commands {
            CommandGroup(replacing: .appInfo) { AboutCommand() }
        }

        Window("Galeri Komponen", id: "galeri") {
            KitGallery().frame(minWidth: 1000, minHeight: 700)
        }
        .defaultSize(width: 1440, height: 900)

        Window("Tentang Nail", id: "tentang") {
            NoticesView().frame(minWidth: 520, minHeight: 420)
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
