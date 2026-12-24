import SwiftUI

/// Pemilih warna: satu kotak gradasi, satu contoh warna, dan beberapa warna siap pakai.
struct KitColorPicker: View {
    @Binding var selection: UInt32
    var presets: [UInt32] = [0x2FB3A8, 0x2F6B4F, 0x2B2A2D, 0x635F5B, 0xF1EFEC, 0x48A0C8]

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hue: Double = 0.486
    @State private var brightness: Double = 0.9

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            square
            HStack(spacing: 12) {
                Color.clear
                    .frame(width: 44, height: 44)
                    .surface(RoundedRectangle(cornerRadius: 16, style: .continuous), .raised, amount: 0.6, fill: current)
                VStack(alignment: .leading, spacing: 2) {
                    Text(hexLabel).font(.nailMono(13))
                    Text("Warna project").font(.nail(13)).foregroundStyle(Theme.secondary)
                }
            }
            KitFlow(spacing: 12, rowSpacing: 12) {
                ForEach(presets, id: \.self) { value in
                    Button {
                        withAnimation(Theme.ease(reduceMotion)) { selection = value }
                    } label: {
                        Color.clear
                            .frame(width: 34, height: 34)
                            .surface(Circle(), .raised, amount: 0.6, fill: Color(hex: value))
                            .overlay {
                                if value == selection {
                                    Circle().strokeBorder(Theme.coral, lineWidth: 2).padding(-3)
                                }
                            }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Warna \(String(format: "%06X", value))")
                }
            }
        }
        .padding(18)
        .frame(maxWidth: 420, alignment: .leading)
        .surface(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
    }

    /// Kotak gradasi: mendatar untuk warna, menurun untuk gelapnya.
    private var square: some View {
        LinearGradient(colors: [Color(hex: 0xFFFFFF), Color(hue: hue, saturation: 1, brightness: 1)], startPoint: .leading, endPoint: .trailing)
            .overlay {
                LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom)
            }
            .frame(height: 120)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(alignment: .topLeading) {
                GeometryReader { geometry in
                    ZStack {
                        Circle().fill(.white).frame(width: 20, height: 20)
                    }
                    .shadow(color: .black.opacity(0.4), radius: 3, y: 2)
                    .position(x: hue * geometry.size.width, y: (1 - brightness) * geometry.size.height)
                }
            }
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        hue = min(1, max(0, value.location.x / 320))
                        brightness = min(1, max(0, 1 - value.location.y / 120))
                        selection = currentHex
                    }
            )
            .accessibilityLabel("Pilih warna")
    }

    private var current: Color {
        selection == currentHex ? Color(hue: hue, saturation: brightness < 0.05 ? 0 : 1, brightness: 1) : Color(hex: selection)
    }

    private var currentHex: UInt32 {
        let color = NSColor(calibratedHue: hue, saturation: 1, brightness: max(0.05, 1 - brightness), alpha: 1)
        let rgb = color.usingColorSpace(.sRGB) ?? color
        return UInt32(rgb.redComponent * 255) << 16 | UInt32(rgb.greenComponent * 255) << 8 | UInt32(rgb.blueComponent * 255)
    }

    private var hexLabel: String { String(format: "#%06X", selection) }
}
