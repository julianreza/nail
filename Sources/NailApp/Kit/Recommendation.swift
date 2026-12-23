import SwiftUI

/// Saran alur dari agent: satu usulan, alasannya, dan beberapa pilihan lain.
struct Recommendation: View {
    let title: String
    var caption = "Saran agent"
    let reason: String
    var alternatives: [KitOption] = []
    /// Tinggi batang kecil di kanan judul; 7 batang seperti di desain.
    var bars: [Double] = [0.4, 0.7, 0.5, 0.9, 0.6, 0.8, 1]
    var onAccept: (String?) -> Void = { _ in }
    var accepted = false
    var onUndo: (() -> Void)?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showAlternatives = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(caption).font(.nail(13)).foregroundStyle(Theme.secondary)
                    Text(title).font(.nail(17, .bold))
                }
                Spacer(minLength: 12)
                barsView
            }
            Text(reason)
                .font(.nail(14))
                .foregroundStyle(Theme.secondary)
                .padding(.top, 8)
                .padding(.bottom, 14)

            if showAlternatives && !alternatives.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(alternatives) { option in
                        Button {
                            onAccept(option.id)
                            withAnimation(Theme.ease(reduceMotion)) { showAlternatives = false }
                        } label: {
                            HStack(spacing: 12) {
                                Text(option.name).font(.nail(14))
                                Spacer(minLength: 12)
                                if let detail = option.detail {
                                    Text(detail).font(.nail(12)).foregroundStyle(Theme.secondary)
                                }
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
                .surface(RoundedRectangle(cornerRadius: 20, style: .continuous), .sunken, amount: 1)
                .padding(.bottom, 14)
            }

            HStack(spacing: 12) {
                if accepted {
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark").font(.system(size: 12, weight: .bold))
                        Text("Dipakai")
                    }
                    .font(.nail(14, .semibold))
                    .foregroundStyle(Theme.success)
                    if let onUndo {
                        KitButton("Urungkan", role: .ghost, action: onUndo)
                    }
                } else {
                    KitButton("Pakai saran", role: .primary) { onAccept(nil) }
                    KitButton("Pilihan lain") {
                        withAnimation(Theme.ease(reduceMotion)) { showAlternatives.toggle() }
                    }
                }
                Spacer(minLength: 0)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .surface(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
        .accessibilityElement(children: .contain)
    }

    private var barsView: some View {
        HStack(alignment: .bottom, spacing: 4) {
            ForEach(Array(bars.enumerated()), id: \.offset) { _, value in
                Color.clear
                    .frame(width: 7, height: max(6, 26 * value))
                    .surface(Capsule(), .small(0.7), fill: Theme.coral)
            }
        }
        .frame(height: 26, alignment: .bottom)
        .accessibilityHidden(true)
    }
}
