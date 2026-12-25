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

    private static let colors: [(name: String, value: UInt32)] = [
        ("Hijau", 0x0F6B4F), ("Biru", 0x2563EB), ("Terakota", 0xB4472A), ("Ungu", 0x6D3FC0), ("Kuning", 0xF2B81F),
    ]

    private var screens: [DesignScreen] { runner.job.designs[Stage.designID] ?? [] }
    private var saved: DesignTheme { runner.job.theme ?? .original }
    private var theme: DesignTheme { trial ?? saved }
    private var fits: Bool { screens.allSatisfy(DesignTheme.fits) }
    private var fromStitch: Bool { runner.job.stage(Stage.designID)?.agent == .stitch }
    private var agentName: String { runner.job.stage(Stage.designID)?.agent.name ?? "Agent" }
    private var wishIsEmpty: Bool { wish.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Tema").font(.nail(16, .bold))
                Spacer(minLength: 8)
                Text("Semua layar").font(.nail(12)).foregroundStyle(Theme.secondary)
            }
            if fits {
                choices
            } else if fromStitch {
                note("Desain dari Stitch belum bisa memakai pilihan tema. Tulis gayanya di bawah.")
            } else {
                note("Warna desain ini tidak bisa dibaca otomatis. \(agentName) perlu menyiapkannya sekali; susunan layarnya tetap sama.")
                KitButton("Siapkan tema", symbol: "paintpalette") { runner.prepareTheme() }
                    .help("Memakai kuota \(agentName) dan bisa beberapa menit")
            }
            group("Gaya lain") {
                KitTextArea("", text: $wish, placeholder: "Mis. tombol menu lebih besar", compact: true) { send() }
                    .accessibilityLabel("Gaya lain untuk semua layar")
                KitButton("Kirim ke \(agentName)", symbol: "paperplane", compact: true) { send() }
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

    // MARK: - Pilihan

    @ViewBuilder
    private var choices: some View {
        group("Tema siap pakai") {
            KitFlow(spacing: 6, rowSpacing: 8) {
                ForEach(DesignTheme.presets, id: \.name) { preset in
                    chip(preset.name, on: theme == preset.theme) { $0 = preset.theme }
                }
            }
        }
        group("Warna utama") {
            KitFlow(spacing: 8, rowSpacing: 10) {
                chip("Asli", on: theme.primary == nil) { $0.primary = nil }
                ForEach(Self.colors, id: \.value) { color in
                    swatch(color.name, color.value)
                }
                ColorPicker("Warna sendiri", selection: custom, supportsOpacity: false)
                    .labelsHidden()
                    .frame(height: 34)
                    .help("Pilih warna sendiri")
            }
        }
        group("Latar") {
            options(\.backdrop, [("Terang", .light), ("Krem", .cream), ("Gelap", .dark)])
        }
        group("Huruf") {
            options(\.typeface, [("Bersih", .clean), ("Klasik", .classic), ("Bulat", .round)])
        }
        group("Sudut") {
            options(\.corners, [("Tegas", .sharp), ("Sedang", .medium), ("Bulat", .round)])
        }
        HStack(spacing: 10) {
            KitButton("Pakai tema", role: .primary, compact: true) {
                runner.setTheme(theme)
                if runner.job.theme ?? .original == theme { trial = nil }
            }
            KitButton("Kembalikan", role: .ghost, compact: true) { trial = nil }
        }
        .disabled(theme == saved)
    }

    private func group(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.nail(13)).foregroundStyle(Theme.secondary)
            content()
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }

    private func options<Value: Equatable>(_ part: WritableKeyPath<DesignTheme, Value?>, _ values: [(String, Value)]) -> some View {
        KitFlow(spacing: 6, rowSpacing: 8) {
            chip("Asli", on: theme[keyPath: part] == nil) { $0[keyPath: part] = nil }
            ForEach(values, id: \.0) { name, value in
                chip(name, on: theme[keyPath: part] == value) { $0[keyPath: part] = value }
            }
        }
    }

    private func change(_ edit: (inout DesignTheme) -> Void) {
        var next = theme
        edit(&next)
        trial = next == saved ? nil : next
    }

    private func chip(_ name: String, on: Bool, edit: @escaping (inout DesignTheme) -> Void) -> some View {
        Button { change(edit) } label: {
            Text(name)
                .font(.nail(13, .semibold))
                .foregroundStyle(on ? Theme.coralText : Theme.text)
                .padding(.horizontal, 9)
                .frame(minHeight: 34)
                .surface(Capsule(), on ? .sunken : .raised, amount: 0.6)
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? [.isSelected] : [])
    }

    private func swatch(_ name: String, _ value: UInt32) -> some View {
        Button { change { $0.primary = value } } label: {
            Color.clear
                .frame(width: 34, height: 34)
                .surface(Circle(), .raised, amount: 0.6, fill: Color(hex: value))
                .overlay {
                    if theme.primary == value { Circle().strokeBorder(Theme.coralText, lineWidth: 2).padding(-4) }
                }
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(name)
        .accessibilityLabel(name)
        .accessibilityAddTraits(theme.primary == value ? [.isSelected] : [])
    }

    private var custom: Binding<Color> {
        Binding { Color(hex: theme.primary ?? 0x808080) } set: { color in
            guard let rgb = NSColor(color).usingColorSpace(.sRGB) else { return }
            func part(_ value: CGFloat) -> UInt32 { UInt32((min(1, max(0, value)) * 255).rounded()) }
            change { $0.primary = part(rgb.redComponent) << 16 | part(rgb.greenComponent) << 8 | part(rgb.blueComponent) }
        }
    }
}
