import SwiftUI

/// Tombol ikon bulat 44 pt. `look` datar untuk aksi dalam baris, timbul untuk aksi
/// utama; `isOn` membuat tombol tetap tertekan (mis. tombol yang menyala).
struct IconButton: View {
    enum Look { case plain, raised }

    let systemImage: String
    let help: String
    var look: Look = .plain
    var isOn = false
    var size: CGFloat = 44
    let action: () -> Void

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovered = false
    @FocusState private var focused: Bool

    init(systemImage: String, help: String, look: Look = .plain, isOn: Bool = false,
         size: CGFloat = 44, action: @escaping () -> Void) {
        self.systemImage = systemImage
        self.help = help
        self.look = look
        self.isOn = isOn
        self.size = size
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: size >= 44 ? 16 : 14, weight: .semibold))
                .foregroundStyle(foreground)
                .frame(width: size, height: size)
        }
        .buttonStyle(KitPressStyle(shape: Circle(), depth: depth, amount: 0.8,
                                   fill: look == .raised && isEnabled ? Theme.base : .clear))
        .focusable(interactions: .activate)
        .focused($focused)
        .kitFocusRing(focused, Circle())
        .help(help)
        .accessibilityLabel(help)
        .animation(Theme.hover(reduceMotion), value: hovered)
        .animation(Theme.hover(reduceMotion), value: isOn)
        .onHover { hovered = $0 }
    }

    private var depth: Depth {
        if isOn { return .sunken }
        return look == .raised && isEnabled ? .raised : .flat
    }

    private var foreground: Color {
        guard isEnabled else { return Theme.secondary }
        return hovered || isOn ? Theme.text : Theme.secondary
    }
}
