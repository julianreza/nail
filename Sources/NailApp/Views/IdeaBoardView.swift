import NailCore
import SwiftUI

/// Papan ide Brainstorm: masalahnya di atas, keputusan pemilik di sebelah asumsi agent.
struct IdeaBoardView: View {
    let board: IdeaBoard
    /// Nil selama asumsinya tidak bisa dikoreksi.
    var correction: Correction?

    struct Correction {
        /// Penjelasan di bawah isian, misalnya bahwa jawaban yang sudah dipilih ikut terkirim.
        var hint: String?
        /// Teks yang belum dikirim, per asumsi.
        let draft: (String) -> Binding<String>
        /// Mengembalikan false kalau koreksinya ditolak.
        let send: (String) -> Bool
    }

    @State var correcting: String?
    @State private var width: CGFloat = 900

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            if !board.problem.isEmpty || !board.build.isEmpty { summaryCard }
            if width >= 700, !left.isEmpty, !right.isEmpty {
                HStack(alignment: .top, spacing: 22) {
                    column(left)
                    column(right)
                }
            } else {
                // Asumsi tepat setelah keputusan, karena itu yang perlu diperiksa pemilik.
                column((left + right).sorted { $0.rawValue < $1.rawValue })
            }
            ForEach(Array(board.others.enumerated()), id: \.offset) { _, section in
                card(section.title.isEmpty ? "Pengantar" : section.title) { MarkdownText(section.text) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Papan ide")
    }

    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            if !board.problem.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Masalah dan pemakai").font(.nail(12, .semibold)).foregroundStyle(Theme.secondary)
                    if board.problem.contains("\n") {
                        MarkdownText(board.problem)
                    } else {
                        Text(MarkdownText.attributed(board.problem)).font(.nail(18, .semibold)).textSelection(.enabled)
                    }
                }
            }
            if !board.build.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Yang dibangun").font(.nail(12, .semibold)).foregroundStyle(Theme.secondary)
                    MarkdownText(board.build)
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .kitCard(padding: 22, radius: Theme.sectionRadius)
        .accessibilityElement(children: .contain)
    }

    // MARK: - Kolom

    private enum Part: Int { case decisions, assumptions, open, excluded }

    private var left: [Part] {
        (board.decisions.isEmpty ? [] : [.decisions]) + (board.excluded.isEmpty ? [] : [.excluded])
    }
    private var right: [Part] {
        (board.assumptions.isEmpty ? [] : [.assumptions]) + (board.open.isEmpty ? [] : [.open])
    }

    private func column(_ parts: [Part]) -> some View {
        VStack(alignment: .leading, spacing: 22) {
            ForEach(parts, id: \.self) { part in
                switch part {
                case .decisions: list("Keputusan Anda", symbol: "checkmark.circle", board.decisions)
                case .excluded: list("Tidak termasuk", symbol: "nosign", board.excluded)
                case .open: list("Masih terbuka", symbol: "questionmark.circle", board.open)
                case .assumptions:
                    card("Asumsi agent", symbol: "lightbulb") {
                        ForEach(Array(board.assumptions.enumerated()), id: \.offset) { _, text in assumption(text) }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    private func list(_ title: String, symbol: String, _ items: [String]) -> some View {
        card(title, symbol: symbol) {
            ForEach(Array(items.enumerated()), id: \.offset) { _, text in MarkdownText(text) }
        }
    }

    private func card(_ title: String, symbol: String? = nil, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                if let symbol {
                    Image(systemName: symbol).font(.system(size: 15, weight: .semibold)).foregroundStyle(Theme.secondary)
                }
                Text(title).font(.nail(16, .bold))
            }
            content()
        }
        .fixedSize(horizontal: false, vertical: true)
        .kitCard(padding: 22, radius: Theme.sectionRadius)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }

    // MARK: - Koreksi

    @ViewBuilder
    private func assumption(_ text: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                MarkdownText(text)
                if correction != nil, correcting != text {
                    KitButton("Koreksi", symbol: "pencil", compact: true) { correcting = text }
                        .help("Tulis yang benar, lalu agent memperbarui papannya")
                        .accessibilityLabel("Koreksi asumsi: \(text)")
                }
            }
            if let correction, correcting == text {
                let draft = correction.draft(text)
                KitTextArea("Yang benar", text: draft, placeholder: "Misalnya: dua toko sejak awal", compact: true,
                            autofocus: true) { send(text, correction) }
                if let hint = correction.hint {
                    Text(hint).font(.nail(12)).foregroundStyle(Theme.secondary)
                }
                HStack(spacing: 12) {
                    KitButton("Kirim koreksi", symbol: "arrow.up", compact: true) { send(text, correction) }
                        .disabled(draft.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    KitButton("Batal", compact: true) {
                        draft.wrappedValue = ""
                        correcting = nil
                    }
                }
            }
        }
    }

    private func send(_ text: String, _ correction: Correction) {
        if correction.send(text) { correcting = nil }
    }
}
