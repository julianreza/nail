import SwiftUI

/// Kotak cekung yang isinya bisa digeser.
struct KitScrollArea<Content: View>: View {
    var height: CGFloat = 150
    var label: String?
    @ViewBuilder var content: Content

    init(height: CGFloat = 150, label: String? = nil, @ViewBuilder content: () -> Content) {
        self.height = height
        self.label = label
        self.content = content()
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) { content }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
        }
        .frame(height: height)
        .padding(8)
        .surface(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous), .sunken, amount: 1.1)
        .accessibilityLabel(label ?? "Daftar")
    }
}

/// Dua panel dengan batas yang bisa digeser.
struct KitResizable<Left: View, Right: View>: View {
    @Binding var leftWidth: CGFloat
    var minWidth: CGFloat = 160
    var maxWidth: CGFloat = 420
    let left: Left
    let right: Right

    @State private var start: CGFloat?

    init(leftWidth: Binding<CGFloat>, minWidth: CGFloat = 160, maxWidth: CGFloat = 420,
         @ViewBuilder left: () -> Left, @ViewBuilder right: () -> Right) {
        self._leftWidth = leftWidth
        self.minWidth = minWidth
        self.maxWidth = maxWidth
        self.left = left()
        self.right = right()
    }

    var body: some View {
        HStack(spacing: 0) {
            left.frame(width: leftWidth)
            handle
            right.frame(maxWidth: .infinity, alignment: .leading)
        }
        .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
        .surface(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous), .sunken, amount: 1.1)
    }

    private var handle: some View {
        Color.clear
            .frame(width: 18)
            .overlay {
                Color.clear
                    .frame(width: 8, height: 56)
                    .surface(Capsule(), .raised, amount: 0.5)
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture()
                    .onChanged { value in
                        let base = start ?? leftWidth
                        if start == nil { start = base }
                        leftWidth = min(maxWidth, max(minWidth, base + value.translation.width))
                    }
                    .onEnded { _ in start = nil }
            )
            .accessibilityLabel("Geser batas panel")
    }
}
