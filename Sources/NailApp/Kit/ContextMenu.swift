import SwiftUI

/// Panel kecil yang muncul saat diklik atau diklik kanan di sebuah area.
struct KitContextMenu<Content: View>: View {
    let items: [KitMenuItem]
    var onSelect: (KitMenuItem) -> Void = { _ in }
    @ViewBuilder var content: Content

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var open = false

    var body: some View {
        ZStack(alignment: .center) {
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .surface(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous), .sunken, amount: 1.1)
                .contentShape(Rectangle())
                .onTapGesture { withAnimation(Theme.ease(reduceMotion)) { open.toggle() } }
                .contextMenu {
                    ForEach(items) { item in
                        Button(item.title) { onSelect(item) }
                    }
                }
            if open {
                menu
                    .transition(.opacity)
            }
        }
    }

    private var menu: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(items) { item in
                Button {
                    onSelect(item)
                    withAnimation(Theme.ease(reduceMotion)) { open = false }
                } label: {
                    HStack(spacing: 12) {
                        if let symbol = item.symbol {
                            Image(systemName: symbol).font(.system(size: 13, weight: .semibold)).frame(width: 18)
                        }
                        Text(item.title).font(.nail(14))
                        Spacer(minLength: 12)
                    }
                    .foregroundStyle(Theme.text)
                    .padding(.horizontal, 14)
                    .frame(minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(6)
        .frame(width: 210, alignment: .leading)
        .surface(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
    }
}
