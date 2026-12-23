import SwiftUI

/// Pintasan papan ketik, mis. ⌘K.
struct Kbd: View {
    let keys: String

    init(_ keys: String) { self.keys = keys }

    var body: some View {
        Text(keys)
            .font(.nail(12, .medium))
            .foregroundStyle(Theme.secondary)
            .padding(.horizontal, 7)
            .frame(minWidth: 26, minHeight: 26)
            .surface(RoundedRectangle(cornerRadius: 9, style: .continuous), .small(0.8))
            .accessibilityLabel(keys)
    }
}

/// Garis pemisah cekung, dengan teks di tengahnya kalau perlu.
struct KitSeparator: View {
    var label: String?

    init(_ label: String? = nil) { self.label = label }

    var body: some View {
        if let label {
            HStack(spacing: 14) {
                line
                Text(label).font(.nail(12, .medium)).foregroundStyle(Theme.secondary).fixedSize()
                line
            }
        } else {
            line
        }
    }

    private var line: some View {
        Color.clear
            .frame(maxWidth: .infinity, minHeight: 3, maxHeight: 3)
            .surface(Capsule(), .sunken, amount: 0.6)
    }
}
