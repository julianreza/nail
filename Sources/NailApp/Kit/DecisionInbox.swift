import SwiftUI

/// Satu keputusan yang tampil di kotak "Butuh Anda".
struct DecisionInbox: View {
    let decisions: [Decision]
    var title = "Butuh keputusan"
    /// Apa yang baru saja dijawab, supaya pemilik bisa mengurungkannya.
    var lastAnswered: String?
    let onDecide: (Decision, DecisionAction) -> Void
    var onUndo: (() -> Void)?

    init(decisions: [Decision], title: String = "Butuh keputusan", lastAnswered: String? = nil,
         onDecide: @escaping (Decision, DecisionAction) -> Void = { _, _ in }, onUndo: (() -> Void)? = nil) {
        self.decisions = decisions
        self.title = title
        self.lastAnswered = lastAnswered
        self.onDecide = onDecide
        self.onUndo = onUndo
    }

    enum DecisionAction { case primary, secondary }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                Text(title).font(.nail(16, .bold))
                if !decisions.isEmpty {
                    Text("\(decisions.count)")
                        .font(.nail(13, .bold))
                        .foregroundStyle(Theme.onCoral)
                        .frame(minWidth: 26, minHeight: 26)
                        .surface(Capsule(), .flat, fill: Theme.coral)
                }
                Spacer(minLength: 0)
            }
            .padding(.bottom, decisions.isEmpty ? 0 : 6)

            if decisions.isEmpty {
                EmptyState(title: "Tidak ada yang menunggu",
                           detail: "Agent terus bekerja. Anda diberi tahu kalau ada keputusan baru.",
                           symbol: "checkmark")
                    .padding(.top, 6)
            } else {
                ForEach(decisions) { decision in
                    row(decision)
                }
            }

            if let lastAnswered, let onUndo {
                HStack(spacing: 12) {
                    Image(systemName: "arrow.uturn.backward")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Theme.secondary)
                    Text(lastAnswered).font(.nail(13)).foregroundStyle(Theme.secondary)
                    Spacer(minLength: 8)
                    Button("Urungkan", action: onUndo)
                        .buttonStyle(.plain)
                        .font(.nail(13, .semibold))
                        .foregroundStyle(Theme.coralText)
                }
                .frame(minHeight: 44)
            }
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .surface(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
    }

    private func row(_ decision: Decision) -> some View {
        // Di panel sempit tata letak mendatar tidak muat, jadi tombolnya pindah ke bawah.
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: 12) {
                text(decision)
                Spacer(minLength: 12)
                buttons(decision)
            }
            VStack(alignment: .leading, spacing: 12) {
                text(decision)
                buttons(decision)
            }
        }
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func text(_ decision: Decision) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(decision.title).font(.nail(14, .semibold))
            if let detail = decision.detail {
                Text(detail).font(.nail(13)).foregroundStyle(Theme.secondary)
            }
        }
    }

    private func buttons(_ decision: Decision) -> some View {
        HStack(spacing: 12) {
            KitButton(decision.primary, role: .primary, compact: true) { onDecide(decision, .primary) }
            if let secondary = decision.secondary {
                KitButton(secondary, compact: true) { onDecide(decision, .secondary) }
            }
        }
        .fixedSize()
    }
}
