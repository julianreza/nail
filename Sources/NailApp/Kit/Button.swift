import SwiftUI

/// Tombol. Timbul saat diam, cekung saat ditekan; coral hanya untuk satu tindakan utama.
struct KitButtonStyle: ButtonStyle {
    enum Role: Equatable {
        case primary, secondary, ghost, destructive
    }

    var role: Role = .secondary
    var loading = false
    /// Tombol kecil di dalam kartu: tinggi 36 dan huruf 13.
    var compact = false

    func makeBody(configuration: Configuration) -> some View {
        Look(role: role, loading: loading, compact: compact, configuration: configuration)
    }

    private struct Look: View {
        let role: Role
        let loading: Bool
        let compact: Bool
        let configuration: Configuration

        @Environment(\.isEnabled) private var isEnabled
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        @State private var hovered = false

        var body: some View {
            HStack(spacing: 8) {
                if loading { Spinner(size: compact ? 14 : 16) }
                configuration.label
            }
            .font(.nail(compact ? 13 : 14, .semibold))
            .foregroundStyle(foreground)
            .padding(.horizontal, compact ? 14 : 20)
            .frame(minHeight: compact ? Theme.smallControlHeight : Theme.controlHeight)
            .surface(Capsule(), depth, amount: amount, fill: fill)
            .contentShape(Capsule())
            .animation(Theme.hover(reduceMotion), value: hovered)
            .onHover { hovered = $0 }
            .allowsHitTesting(isEnabled && !loading)
        }

        private var isActive: Bool { configuration.isPressed || loading }

        private var depth: Depth {
            if isActive { return .sunken }
            if !isEnabled || role == .ghost { return .flat }
            return .raised
        }

        private var amount: CGFloat {
            guard depth == .raised else { return 1 }
            return hovered ? 1.2 : 0.8
        }

        private var fill: Color {
            // Tombol mati selalu memakai dasar tanpa bayangan, supaya tindakan utama
            // (coral) tidak tampak bisa ditekan saat masih terkunci.
            guard isEnabled else { return Theme.base }
            return switch role {
            case .primary: Theme.coral
            case .secondary, .destructive: Theme.base
            case .ghost: Color.clear
            }
        }

        private var foreground: Color {
            guard isEnabled else { return Theme.secondary }
            switch role {
            case .primary: return Theme.onCoral
            case .secondary: return Theme.text
            case .ghost: return hovered ? Theme.text : Theme.secondary
            case .destructive: return Theme.coralText
            }
        }
    }
}

/// Tombol siap pakai dengan garis fokus keyboard.
struct KitButton: View {
    let title: String
    var role: KitButtonStyle.Role = .secondary
    var symbol: String?
    var loading = false
    var compact = false
    let action: () -> Void

    @FocusState private var focused: Bool

    init(_ title: String, role: KitButtonStyle.Role = .secondary, symbol: String? = nil,
         loading: Bool = false, compact: Bool = false, action: @escaping () -> Void) {
        self.title = title
        self.role = role
        self.symbol = symbol
        self.loading = loading
        self.compact = compact
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            if let symbol {
                Label(title, systemImage: symbol)
            } else {
                Text(title)
            }
        }
        .buttonStyle(KitButtonStyle(role: role, loading: loading, compact: compact))
        .focusable()
        .focused($focused)
        .kitFocusRing(focused, Capsule())
        .disabled(loading)
    }
}
