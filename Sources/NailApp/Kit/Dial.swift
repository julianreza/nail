import SwiftUI

/// Dial: cincin cekung dengan kenop timbul di tengahnya, dipakai untuk pekerjaan
/// yang sedang berjalan. `progress` 0 sampai 1 mengisi cincinnya dengan coral.
struct KitDial<Content: View>: View {
    var progress: Double?
    var size: CGFloat = 110
    @ViewBuilder var content: Content

    init(progress: Double? = nil, size: CGFloat = 110, @ViewBuilder content: () -> Content) {
        self.progress = progress
        self.size = size
        self.content = content()
    }

    var body: some View {
        ZStack {
            Well(shape: Circle(), width: size, amount: 1.1)
            if let progress {
                Circle()
                    .trim(from: 0, to: max(0.02, min(1, progress)))
                    .stroke(Theme.coral, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .frame(width: size, height: size)
                    .rotationEffect(.degrees(-90))
            }
            ZStack { content }
                .foregroundStyle(Theme.text)
                .frame(width: size * 0.66, height: size * 0.66)
                .surface(Circle(), .raised, amount: 0.9, fill: Theme.knob)
        }
        .frame(width: size, height: size)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Kemajuan")
        .accessibilityValue(progress.map { "\(Int($0 * 100)) persen" } ?? "tidak diketahui")
    }
}
