import SwiftUI

/// Lingkaran yang berputar selama agent bekerja. Diam kalau Reduce Motion aktif.
struct Spinner: View {
    var size: CGFloat = 18
    var color: Color = Theme.coral

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var turn = false

    var body: some View {
        Circle()
            .trim(from: 0.08, to: 0.72)
            .stroke(color, style: StrokeStyle(lineWidth: max(2, size * 0.11), lineCap: .round))
            .frame(width: size, height: size)
            .rotationEffect(.degrees(turn ? 360 : 0))
            .animation(reduceMotion ? nil : .linear(duration: 0.9).repeatForever(autoreverses: false), value: turn)
            .onAppear { turn = true }
            .accessibilityLabel("Sedang bekerja")
    }
}

/// Pil "agent sedang mengerjakan tahap ini". Teksnya berkilau selama bekerja,
/// selesai berarti satu tanda centang.
struct ThinkingLoader: View {
    let phase: String
    var done = false

    var body: some View {
        HStack(spacing: 8) {
            if done {
                Image(systemName: "checkmark").font(.system(size: 13, weight: .bold)).foregroundStyle(Theme.success)
            } else {
                Spinner(size: 16, color: Theme.coralText)
            }
            if done {
                Text(phase).font(.nail(14, .semibold)).foregroundStyle(Theme.text)
            } else {
                ShimmerText(phase, size: 14, weight: .semibold, base: Theme.secondary, glint: Theme.skeletonText)
            }
        }
        .padding(.horizontal, 20)
        .frame(minHeight: Theme.controlHeight)
        .surface(Capsule(), .raised, amount: 0.8)
        .accessibilityElement(children: .combine)
    }
}
