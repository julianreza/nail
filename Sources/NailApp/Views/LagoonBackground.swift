import SwiftUI

/// Latar cair pohon keputusan dan peta ide: warna hijau laut yang mengalir pelan.
///
/// Paling banyak 30 gambar per detik, dan berhenti saat jendela tidak aktif.
struct LagoonBackground: View {
    /// Diam selama ada latar cair lain yang bergerak di layar.
    var isPaused = false

    @State private var clock = Clock()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.appearsActive) private var appearsActive

    /// Waktu yang hanya berjalan selama latarnya bergerak, supaya tidak melompat setelah jeda.
    private final class Clock {
        var time = 0.0
        private var last: Date?

        func step(to now: Date) -> Double {
            time += min(max(now.timeIntervalSince(last ?? now), 0), 0.1)
            last = now
            return time
        }
    }

    var body: some View {
        let isStill = reduceMotion || Capture.isOffscreen
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: isStill || isPaused || !appearsActive)) { context in
            MeshGradient(width: 3, height: 3, points: Self.points(isStill ? 0 : clock.step(to: context.date)),
                         colors: Theme.lagoon)
        }
        .accessibilityHidden(true)
    }

    /// Sudutnya tetap. Titik tengah tiap sisi bergeser sepanjang sisinya, dan titik tengah bergeser bebas.
    private static func points(_ time: Double) -> [SIMD2<Float>] {
        func sway(_ period: Double, _ phase: Double) -> Float { Float(0.12 * sin(time * 2 * .pi / period + phase)) }
        return [
            [0, 0], [0.42 + sway(17, 0.4), 0], [1, 0],
            [0, 0.5 + sway(19, 1.1)], [0.5 + sway(14, 2.2), 0.45 + sway(21, 0.7)], [1, 0.5 + sway(22, 3)],
            [0, 1], [0.55 + sway(16, 4.1), 1], [1, 1],
        ]
    }
}
