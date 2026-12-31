import NailCore
import SwiftUI

/// Kartu Tema di Desain UI: pilihannya langsung terlihat di kanvas, dan baru disimpan
/// saat "Pakai tema" ditekan.
struct DesignThemeCard: View {
    let runner: JobRunner
    /// Tema yang sedang dicoba; nil mengikuti yang tersimpan.
    @Binding var trial: DesignTheme?
    /// Permintaan bebas yang sedang ditulis, disimpan pemanggilnya supaya tidak hilang.
    @Binding var wish: String

    private var screens: [DesignScreen] { runner.job.designs[Stage.designID] ?? [] }
    private var saved: DesignTheme { runner.job.theme ?? .original }
    private var theme: DesignTheme { trial ?? saved }
    private var fits: Bool { screens.allSatisfy(DesignTheme.fits) }
    private var fromStitch: Bool { runner.job.stage(Stage.designID)?.agent == .stitch }
    private var agentName: String { runner.job.stage(Stage.designID)?.agent.name ?? "Agent" }
    private var worker: String { runner.job.stage(Stage.designID)?.worker ?? "Agent" }
    private var wishIsEmpty: Bool { wish.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Tema").font(.nail(16, .bold))
                Spacer(minLength: 8)
                Text("Semua layar").font(.nail(12)).foregroundStyle(Theme.secondary)
            }
            if fits {
                DesignThemePicker(theme: Binding { theme } set: { trial = $0 == saved ? nil : $0 })
                HStack(spacing: 10) {
                    KitButton("Pakai tema", role: .primary, compact: true) {
                        runner.setTheme(theme)
                        if runner.job.theme ?? .original == theme { trial = nil }
                    }
                    KitButton("Kembalikan", role: .ghost, compact: true) { trial = nil }
                }
                .disabled(theme == saved)
            } else if fromStitch {
                note("Desain dari Stitch belum bisa memakai pilihan tema. Tulis gayanya di bawah.")
            } else {
                note("Warna desain ini tidak bisa dibaca otomatis. \(worker) perlu menyiapkannya sekali; susunan layarnya tetap sama.")
                KitButton("Siapkan tema", symbol: "paintpalette") { runner.prepareTheme() }
                    .help("Memakai kuota \(agentName) dan bisa beberapa menit")
            }
            ThemeGroup("Gaya lain") {
                KitTextArea("", text: $wish, placeholder: "Mis. tombol menu lebih besar", compact: true) { send() }
                    .accessibilityLabel("Gaya lain untuk semua layar")
                KitButton("Kirim ke \(worker)", symbol: "paperplane", compact: true) { send() }
                    .disabled(wishIsEmpty)
                    .help("Merevisi semua layar, beserta komentar yang belum dikirim")
            }
        }
        .kitCard(padding: 22, radius: Theme.sectionRadius)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Tema desain")
    }

    private func send() {
        guard !wishIsEmpty, runner.job.canRestyle else { return }
        runner.requestRestyle(wish)
        if runner.job.stageStatus[Stage.designID] == .running { wish = "" }
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.nail(13)).foregroundStyle(Theme.secondary).fixedSize(horizontal: false, vertical: true)
    }
}
