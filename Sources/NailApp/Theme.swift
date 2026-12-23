import AppKit
import NailCore
import SwiftUI

/// Warna dan gerakan dari desain di docs/design. Satu material; kedalaman datang dari bayangan.
enum Theme {
    static let base = dynamic(0xEBE9E5, 0x2A2A2D)
    static let light = dynamic(0xFFFFFF, 0x414147)
    static let shade = dynamic(0xCDC8C1, 0x141416)
    static let knob = dynamic(0xF1EFEC, 0x303034)
    static let text = dynamic(0x2B2A2D, 0xECEAE6)
    static let secondary = dynamic(0x635F5B, 0xABA8A3)
    static let coral = Color(hex: 0xEE7350)
    static let coralText = dynamic(0xA93C19, 0xF79A7E)
    static let onCoral = Color(hex: 0x2B2A2D)
    static let success = dynamic(0x2F6B4F, 0x8FCBAE)
    static let reading = dynamic(0xF8F7F5, 0x1F1F22)
    static let highlight = dynamic(0xF6E3DA, 0x4A332B)

    static let ease = Animation.timingCurve(0.22, 1, 0.36, 1, duration: 0.4)
    static let hover = Animation.easeOut(duration: 0.14)

    private static func dynamic(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            NSColor(hex: appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light)
        })
    }
}

extension NSColor {
    nonisolated convenience init(hex: UInt32) {
        self.init(srgbRed: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

extension Color {
    init(hex: UInt32) { self.init(nsColor: NSColor(hex: hex)) }
}

extension Font {
    static func nail(_ size: CGFloat = 14, _ weight: Font.Weight = .medium) -> Font { .system(size: size, weight: weight) }
    static func nailMono(_ size: CGFloat = 13) -> Font { .system(size: size, weight: .medium, design: .monospaced) }
}

extension AgentID {
    var name: String {
        switch self {
        case .claude: "Claude"
        case .codex: "Codex"
        case .hermes: "Hermes"
        }
    }

    var symbol: String {
        switch self {
        case .claude: "asterisk"
        case .codex: "hexagon"
        case .hermes: "bird"
        }
    }
}

enum Depth { case raised, sunken, flat }

/// Permukaan timbul atau cekung. `amount` 1 untuk kartu; makin kecil untuk kontrol.
struct Surface<S: Shape>: View {
    let shape: S
    var depth: Depth = .raised
    var amount: CGFloat = 1
    var fill: Color = Theme.base

    var body: some View {
        switch depth {
        case .raised:
            shape.fill(fill)
                .shadow(color: Theme.light, radius: 6 * amount, x: -5 * amount, y: -5 * amount)
                .shadow(color: Theme.shade, radius: 7 * amount, x: 6 * amount, y: 6 * amount)
        case .sunken:
            shape.fill(fill
                .shadow(.inner(color: Theme.shade, radius: 4.5 * amount, x: 4 * amount, y: 4 * amount))
                .shadow(.inner(color: Theme.light, radius: 4.5 * amount, x: -4 * amount, y: -4 * amount)))
        case .flat:
            shape.fill(fill)
        }
    }
}

extension View {
    func surface(_ shape: some Shape, _ depth: Depth = .raised, amount: CGFloat = 1, fill: Color = Theme.base) -> some View {
        background { Surface(shape: shape, depth: depth, amount: amount, fill: fill) }
    }

    func kitCard(padding: CGFloat = 20) -> some View {
        self.padding(padding).frame(maxWidth: .infinity, alignment: .leading)
            .surface(RoundedRectangle(cornerRadius: 26, style: .continuous))
    }
}
