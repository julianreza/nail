import SwiftUI

/// Panel yang terbuka dari sebuah tombol, untuk pengaturan singkat.
struct KitPopover<Content: View>: View {
    let label: String
    var symbol: String?
    var title: String?
    var detail: String?
    var isOpen: Bool
    @ViewBuilder var content: Content

    init(label: String, symbol: String? = nil, title: String? = nil, detail: String? = nil,
         isOpen: Bool = true, @ViewBuilder content: () -> Content) {
        self.label = label
        self.symbol = symbol
        self.title = title
        self.detail = detail
        self.isOpen = isOpen
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            KitButton(label, symbol: symbol) {}
            if isOpen {
                VStack(alignment: .leading, spacing: 0) {
                    if let title { Text(title).font(.nail(14, .bold)) }
                    if let detail {
                        Text(detail)
                            .font(.nail(13))
                            .foregroundStyle(Theme.secondary)
                            .padding(.top, 4)
                            .padding(.bottom, 14)
                    }
                    content
                }
                .padding(20)
                .frame(maxWidth: 320, alignment: .leading)
                .surface(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
            }
        }
    }
}

/// Keterangan kecil yang muncul saat kursor berhenti di atas sesuatu.
struct KitTooltip<Content: View>: View {
    let text: String
    /// Galeri menampilkannya terus supaya bentuknya bisa dinilai.
    var forceShown = false
    /// Sisi tempat keterangannya muncul; `nil` berarti di atas.
    var edge: HorizontalEdge?
    @ViewBuilder var content: Content

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovered = false

    private var shown: Bool { hovered || forceShown }

    private var alignment: Alignment {
        switch edge {
        case .leading: .leading
        case .trailing: .trailing
        case nil: .top
        }
    }

    var body: some View {
        content
            .overlay(alignment: alignment) {
                if shown {
                    Text(text)
                        .font(.nail(13))
                        .foregroundStyle(Theme.reading)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(Theme.text, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .fixedSize()
                        // Selebar 0 di tepi isinya, jadi teksnya meluap ke luar dari tepi itu.
                        .frame(width: edge == nil ? nil : 0, alignment: edge == .leading ? .trailing : .leading)
                        .offset(x: edge == nil ? 0 : (edge == .leading ? -10 : 10), y: edge == nil ? -44 : 0)
                        .allowsHitTesting(false)
                        .transition(.opacity)
                }
            }
            .animation(Theme.hover(reduceMotion), value: shown)
            .onHover { hovered = $0 }
            .accessibilityLabel(text)
    }
}

/// Kartu rincian yang muncul saat kursor berhenti di atas sebuah tautan.
struct KitHoverCard<Content: View>: View {
    let link: String
    let preamble: String
    var postamble: String?
    /// Galeri menampilkannya terus supaya bentuknya bisa dinilai.
    var forceShown = false
    @ViewBuilder var content: Content

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovered = false

    private var shown: Bool { hovered || forceShown }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            (Text(preamble + " ") + Text(link).bold() + (postamble.map { Text(" " + $0) } ?? Text("")))
                .font(.nail(14))
                .onHover { hovered = $0 }
            if shown {
                content
                    .padding(18)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .surface(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
                    .transition(.opacity)
            }
        }
        .animation(Theme.hover(reduceMotion), value: hovered)
    }
}
