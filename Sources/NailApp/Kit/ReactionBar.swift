import SwiftUI

/// Deretan reaksi cepat pada satu balasan.
struct KitReactionBar: View {
    let reactions: [(symbol: String, count: Int, chosen: Bool)]
    var onToggle: (String) -> Void = { _ in }

    var body: some View {
        HStack(spacing: 12) {
            ForEach(reactions, id: \.symbol) { reaction in
                Button {
                    onToggle(reaction.symbol)
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: reaction.symbol).font(.system(size: 14, weight: .semibold))
                        Text("\(reaction.count)").font(.nail(13, .semibold)).foregroundStyle(Theme.secondary)
                    }
                    .foregroundStyle(reaction.chosen ? Theme.coralText : Theme.text)
                    .padding(.horizontal, 14)
                    .frame(minHeight: 44)
                    .surface(Capsule(), reaction.chosen ? .sunken : .raised, amount: 0.7)
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(reaction.symbol) \(reaction.count)")
            }
        }
    }
}
