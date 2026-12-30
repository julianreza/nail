import NailCore
import SwiftUI

/// Papan ide dalam beberapa kartu kecil di bawah pohon keputusan.
struct IdeaSummaryStrip: View {
    let summary: [IdeaBoard.Summary]
    let showAll: () -> Void
    /// Nil selama asumsinya tidak bisa dikoreksi.
    let correct: (() -> Void)?

    @State private var width: CGFloat = 1072

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Papan ide").font(.nail(16, .bold))
                Spacer(minLength: 12)
                KitButton("Lihat semua", compact: true, action: showAll).help("Buka papan ide lengkap")
            }
            if width >= DecisionTreeView.wideWidth {
                row(summary)
            } else {
                ForEach(Array(stride(from: 0, to: summary.count, by: 2)), id: \.self) { row(Array(summary[$0..<min($0 + 2, summary.count)])) }
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Ringkasan papan ide")
    }

    private func row(_ cards: [IdeaBoard.Summary]) -> some View {
        HStack(alignment: .top, spacing: 18) { ForEach(cards, id: \.kind) { card($0) } }
            .fixedSize(horizontal: false, vertical: true)
    }

    private func card(_ part: IdeaBoard.Summary) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text(title(part.kind))
                if part.total > 1 { Text("\(part.total)").monospacedDigit().accessibilityLabel("\(part.total) butir") }
                Spacer(minLength: 4)
                if part.kind == .assumptions, let correct {
                    Button("Koreksi", action: correct)
                        .buttonStyle(.plain)
                        .underline()
                        .help("Buka papan lengkap dan pilih asumsi yang keliru")
                }
            }
            .font(.nail(12, .semibold))
            .foregroundStyle(Theme.coralText)
            ForEach(Array(part.items.enumerated()), id: \.offset) { _, item in
                Text(MarkdownText.attributed(item.replacingOccurrences(of: "\n", with: " ")))
                    .font(.nail(14, part.kind == .build ? .semibold : .medium))
                    .lineLimit(part.items.count > 1 ? 2 : 3)
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .kitCard(padding: 16, radius: 22)
        .accessibilityElement(children: .contain)
    }

    private func title(_ kind: IdeaBoard.Summary.Kind) -> String {
        switch kind {
        case .build: "Yang dibangun"
        case .decisions: "Keputusan Anda"
        case .assumptions: "Asumsi agent"
        case .risks: "Risiko"
        case .open: "Masih terbuka"
        }
    }
}
