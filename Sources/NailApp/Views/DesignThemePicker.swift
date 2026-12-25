import NailCore
import SwiftUI

/// Pilihan tema: siap pakai, warna, latar, huruf, dan sudut. Dipakai di Desain UI dan di Pekerjaan baru.
struct DesignThemePicker: View {
    @Binding var theme: DesignTheme
    /// Nama untuk bagian yang tidak dipilih.
    var unset = "Asli"
    /// False hanya menampilkan tema siap pakai.
    var showsDetails = true

    private static let colors: [(name: String, value: UInt32)] = [
        ("Hijau", 0x0F6B4F), ("Biru", 0x2563EB), ("Terakota", 0xB4472A), ("Ungu", 0x6D3FC0), ("Kuning", 0xF2B81F),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            ThemeGroup("Tema siap pakai") {
                KitFlow(spacing: 6, rowSpacing: 8) {
                    ForEach(DesignTheme.presets, id: \.name) { preset in
                        chip(preset.theme == .original ? unset : preset.name, on: theme == preset.theme) { $0 = preset.theme }
                    }
                }
            }
            if showsDetails { details }
        }
    }

    @ViewBuilder
    private var details: some View {
        ThemeGroup("Warna utama") {
            KitFlow(spacing: 8, rowSpacing: 10) {
                chip(unset, on: theme.primary == nil) { $0.primary = nil }
                ForEach(Self.colors, id: \.value) { color in
                    swatch(color.name, color.value)
                }
                ColorPicker("Warna sendiri", selection: custom, supportsOpacity: false)
                    .labelsHidden()
                    .frame(height: 34)
                    .help("Pilih warna sendiri")
            }
        }
        ThemeGroup("Latar") {
            options(\.backdrop, [("Terang", .light), ("Krem", .cream), ("Gelap", .dark)])
        }
        ThemeGroup("Huruf") {
            options(\.typeface, [("Bersih", .clean), ("Klasik", .classic), ("Bulat", .round)])
        }
        ThemeGroup("Sudut") {
            options(\.corners, [("Tegas", .sharp), ("Sedang", .medium), ("Bulat", .round)])
        }
    }

    private func options<Value: Equatable>(_ part: WritableKeyPath<DesignTheme, Value?>, _ values: [(String, Value)]) -> some View {
        KitFlow(spacing: 6, rowSpacing: 8) {
            chip(unset, on: theme[keyPath: part] == nil) { $0[keyPath: part] = nil }
            ForEach(values, id: \.0) { name, value in
                chip(name, on: theme[keyPath: part] == value) { $0[keyPath: part] = value }
            }
        }
    }

    private func change(_ edit: (inout DesignTheme) -> Void) {
        var next = theme
        edit(&next)
        theme = next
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

/// Judul kecil di atas satu kelompok pilihan.
struct ThemeGroup<Content: View>: View {
    let title: String
    let content: Content

    init(_ title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.nail(13)).foregroundStyle(Theme.secondary)
            content
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }
}
