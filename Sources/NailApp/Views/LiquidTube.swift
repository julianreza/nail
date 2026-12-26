import SwiftUI

/// Tinggi cairan satu tabung, dalam titik dari dasarnya.
nonisolated struct TubeLevel: Equatable, Sendable {
    /// Permukaan teratas, dan batas lapisan "menunggu" di bawahnya.
    var filled = 0.0
    var waited = 0.0

    /// Hari yang berisi selalu terlihat, sependek apa pun, dan kedua lapisannya tetap terbaca.
    init(worked: TimeInterval, waited: TimeInterval, longest: TimeInterval, room: Double) {
        let total = worked + waited
        guard total > 0 else { return }
        filled = max(24, room * total / max(longest, total))
        guard waited > 0 else { return }
        self.waited = worked > 0 ? min(max(11, filled * waited / total), filled - 9) : filled
    }
}

/// Keadaan cairannya. Kelas biasa, supaya tiap langkahnya tidak menggambar ulang layar.
private final class TubeBox {
    /// Cairan baru naik setelah layarnya terlihat.
    var isOpen = false
    /// Jam sendiri: berhenti selama dijeda, supaya riaknya tidak melompat saat lanjut.
    private(set) var time = 0.0
    private(set) var filled = 0.0
    private(set) var waited = 0.0
    /// Guncangan tambahan yang mereda sendiri.
    private(set) var slosh = 0.0
    private var filledSpeed = 0.0
    private var waitedSpeed = 0.0
    private var last: Date?

    func shake() { slosh = 1 }

    func step(to now: Date, toward level: TubeLevel) {
        defer { last = now }
        guard isOpen, let last else { return }
        var left = min(max(now.timeIntervalSince(last), 0), 0.1)
        time += left
        slosh *= exp(-left * 1.6)
        // Langkah kecil, supaya pegasnya tetap stabil saat gambarnya jarang.
        while left > 0 {
            let dt = min(left, 1.0 / 120)
            filledSpeed += (70 * (level.filled - filled) - 9 * filledSpeed) * dt
            waitedSpeed += (70 * (level.waited - waited) - 9 * waitedSpeed) * dt
            filled = max(0, filled + filledSpeed * dt)
            waited = min(filled, max(0, waited + waitedSpeed * dt))
            left -= dt
        }
    }
}

/// Tabung cekung berisi cairan cembung dua lapis, dilihat sedikit dari atas.
struct LiquidTube: View {
    let level: TubeLevel
    /// Urutannya di baris: riak dan waktu naiknya dibuat tidak serempak.
    let index: Int

    static let width: CGFloat = 44
    static let height: CGFloat = 172
    private static let inset: CGFloat = 5
    /// Ruang isi tabung; bagian atasnya disisakan untuk permukaan yang beriak.
    static let room = Double(height - inset * 2) - 20

    @State private var box = TubeBox()
    /// Sedang naik atau terguncang; selebihnya cukup 30 gambar per detik.
    @State private var isLively = true
    @State private var run = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.appearsActive) private var appearsActive

    private var isStill: Bool { reduceMotion || Capture.isOffscreen }
    private var isPaused: Bool { isStill || level.filled == 0 && !isLively || !(appearsActive || isLively) }

    var body: some View {
        Well(shape: Capsule(), width: Self.width, height: Self.height, amount: 1.2)
            .overlay {
                TimelineView(.animation(minimumInterval: isLively ? nil : 1.0 / 30, paused: isPaused)) { context in
                    let _ = isStill ? () : box.step(to: context.date, toward: level)
                    let now = isStill ? (level.filled, level.waited, 1.0, 0.0) : (box.filled, box.waited, box.time, box.slosh)
                    Canvas { context, size in
                        Self.draw(filled: now.0, waited: now.1, time: now.2 + Double(index) * 1.7, slosh: now.3, size: size, in: context)
                    }
                }
                .padding(Self.inset)
            }
            .contentShape(Capsule())
            .onHover { if $0, !isStill { stir() } }
            .task {
                // Layarnya sendiri baru terlihat setelah lelehan atau splash selesai.
                try? await Task.sleep(for: .seconds(0.42))
                while Date() < Splash.reveal, !Task.isCancelled { try? await Task.sleep(for: .milliseconds(30)) }
                try? await Task.sleep(for: .seconds(Double(index) * 0.07))
                guard !Task.isCancelled else { return }
                box.isOpen = true
                stir()
            }
            .onChange(of: level) { if box.isOpen { settle() } }
    }

    private func stir() {
        box.shake()
        settle()
    }

    /// Bergerak penuh sampai cairannya tenang lagi.
    private func settle() {
        run += 1
        let mine = run
        isLively = true
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(2.5))
            if mine == run { isLively = false }
        }
    }

    // MARK: Gambar

    private static func draw(filled: Double, waited: Double, time: Double, slosh: Double, size: CGSize, in context: GraphicsContext) {
        guard filled > 1 else { return }
        let middle = size.width / 2, round = size.width / 2
        var ctx = context
        ctx.clip(to: Path(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: round, style: .circular))

        /// Permukaan lonjong setinggi `level`; menyempit di dasar tabung yang membulat.
        func surface(_ level: Double, sway: Double) -> (front: [CGPoint], back: [CGPoint]) {
            let low = max(0, round - level)
            let half = max(1, (round * round - low * low).squareRoot())
            let y = size.height - level
            func edge(_ side: Double) -> [CGPoint] {
                (0...24).map { step in
                    let u = Double(step) / 12 - 1
                    let tilt = u * sin(time * 1.9 + sway) * (0.9 + 3.6 * slosh)
                    let ripple = sin(u * 3.4 + time * 2.7 + sway) * (0.5 + 1.4 * slosh)
                    let calm = min(1, level / 24)
                    return CGPoint(x: middle + u * half, y: y + side * half * 0.24 * (1 - u * u).squareRoot() + (tilt + ripple) * calm)
                }
            }
            return (edge(1), edge(-1))
        }
        func body(_ front: [CGPoint]) -> Path {
            Path { path in
                path.addLines(front)
                path.addLine(to: CGPoint(x: size.width, y: size.height))
                path.addLine(to: CGPoint(x: 0, y: size.height))
                path.closeSubpath()
            }
        }
        func lid(_ surface: (front: [CGPoint], back: [CGPoint])) -> Path {
            Path { path in
                path.addLines(surface.front + surface.back.reversed())
                path.closeSubpath()
            }
        }

        let top = surface(filled, sway: 0)
        let hasWork = filled - waited > 1
        let whole = body(top.front)
        ctx.fill(whole, with: .color(hasWork ? Theme.workLiquid : Theme.coral))
        if waited > 1, hasWork {
            let seam = surface(waited, sway: 1.3)
            // Batasnya samar terlihat sampai ke sisi belakang, seperti lewat cairan di atasnya.
            ctx.fill(lid(seam), with: .color(Theme.coral.opacity(0.4)))
            ctx.fill(body(seam.front), with: .color(Theme.coral))
            ctx.stroke(Path { $0.addLines(seam.front) }, with: .color(.white.opacity(0.35)), lineWidth: 1)
        }

        // Badannya silinder: terang di kiri, teduh di kanan dan di dasar.
        var round3D = ctx
        round3D.clip(to: whole)
        let all = Path(CGRect(origin: .zero, size: size))
        round3D.fill(all, with: .linearGradient(
            Gradient(stops: [.init(color: .black.opacity(0.16), location: 0), .init(color: .white.opacity(0.26), location: 0.24),
                             .init(color: .white.opacity(0), location: 0.5), .init(color: .black.opacity(0.34), location: 1)]),
            startPoint: .zero, endPoint: CGPoint(x: size.width, y: 0)))
        round3D.fill(all, with: .linearGradient(
            Gradient(colors: [.black.opacity(0), .black.opacity(0.24)]),
            startPoint: CGPoint(x: 0, y: size.height - round * 1.3), endPoint: CGPoint(x: 0, y: size.height)))

        if filled > 44 {
            for bubble in 0..<3 {
                let phase = (time / 5.5 + Double(bubble) * 0.37).truncatingRemainder(dividingBy: 1)
                let radius = 1.3 + 0.5 * Double(bubble)
                let x = middle + sin(time * 1.3 + Double(bubble) * 2.4) * 3 + (Double(bubble) - 1) * 6
                let y = size.height - 12 - phase * (filled - 24)
                round3D.fill(Path(ellipseIn: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)),
                             with: .color(.white.opacity(0.4 * sin(phase * .pi))))
            }
            // Kilau panjang di sisi yang menghadap cahaya.
            var gloss = round3D
            gloss.addFilter(.blur(radius: 1.2))
            gloss.fill(Path(roundedRect: CGRect(x: size.width * 0.19, y: size.height - filled + 14, width: 3.5, height: filled - 32), cornerRadius: 1.75),
                       with: .color(.white.opacity(0.42)))
        }

        // Permukaan atasnya paling terang karena menghadap cahaya.
        let cover = lid(top)
        ctx.fill(cover, with: .color(hasWork ? Theme.workLiquid : Theme.coral))
        ctx.fill(cover, with: .linearGradient(
            Gradient(colors: [.white.opacity(0.62), .white.opacity(0.22)]),
            startPoint: CGPoint(x: 0, y: size.height - filled), endPoint: CGPoint(x: size.width, y: size.height - filled)))
        ctx.stroke(Path { $0.addLines(top.front) }, with: .color(.white.opacity(0.5)), lineWidth: 1)
    }
}
