import SwiftUI

/// Angka yang menggulung saat nilainya berubah.
struct KitNumberTicker: View {
    let value: Int
    var caption: String?
    var onStep: (() -> Void)?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 18) {
            Text("\(value)")
                .font(.system(size: 40, weight: .bold))
                .tracking(-0.03)
                .contentTransition(.numericText(value: Double(value)))
                .animation(Theme.ease(reduceMotion), value: value)
                .accessibilityLabel("\(value)\(caption.map { " " + $0 } ?? "")")
            if let caption {
                Text(caption).font(.nail(13)).foregroundStyle(Theme.secondary)
            }
            if let onStep {
                KitButton("Tambah", symbol: "plus", action: onStep)
            }
        }
    }
}

/// Kata yang muncul satu per satu, dengan tombol untuk mengulanginya.
struct KitTextReveal: View {
    let text: String
    var badge: String?
    var replaySymbol = "arrow.clockwise"

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = 0
    @State private var nonce = 0

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                if let badge {
                    Text(badge).font(.nail(12, .semibold)).foregroundStyle(Theme.secondary)
                }
                Text(words.prefix(shown).joined(separator: " "))
                    .font(.system(size: 20, weight: .bold))
                    .tracking(-0.02)
                    .animation(Theme.ease(reduceMotion), value: shown)
            }
            IconButton(systemImage: replaySymbol, help: "Ulangi", look: .raised, action: replay)
        }
        .task(id: nonce) { await reveal() }
    }

    private var words: [String] {
        text.split(separator: " ").map(String.init)
    }

    private func replay() {
        shown = 0
        nonce += 1
    }

    /// Reduce Motion menampilkan semuanya sekaligus.
    private func reveal() async {
        guard !reduceMotion else { shown = words.count; return }
        for index in 1...max(1, words.count) {
            guard !Task.isCancelled else { return }
            withAnimation(Theme.ease(reduceMotion)) { shown = index }
            try? await Task.sleep(for: .milliseconds(90))
        }
    }
}

/// Latar kotak-kotak cekung, dipakai untuk papan alur yang masih kosong.
struct KitGridBackground<Content: View>: View {
    var cell: CGFloat = 24
    var height: CGFloat = 130
    @ViewBuilder var content: Content

    init(cell: CGFloat = 24, height: CGFloat = 130, @ViewBuilder content: () -> Content) {
        self.cell = cell
        self.height = height
        self.content = content()
    }

    var body: some View {
        ZStack {
            Canvas { context, size in
                var path = Path()
                var x: CGFloat = 0
                while x <= size.width {
                    path.move(to: CGPoint(x: x, y: 0))
                    path.addLine(to: CGPoint(x: x, y: size.height))
                    x += cell
                }
                var y: CGFloat = 0
                while y <= size.height {
                    path.move(to: CGPoint(x: 0, y: y))
                    path.addLine(to: CGPoint(x: size.width, y: y))
                    y += cell
                }
                context.stroke(path, with: .color(Theme.grid), lineWidth: 1)
            }
            content
        }
        .frame(maxWidth: .infinity, minHeight: height, maxHeight: height)
        .surface(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous), .sunken, amount: 1.1)
    }
}
