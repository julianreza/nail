import SwiftUI

extension View {
    /// Pembuka saat Nail baru dijalankan: beberapa tetes menyatu menjadi logo N yang
    /// timbul, lalu huruf itu pecah menjadi kartu-kartu layar pertama. Klik di mana saja melewatinya.
    func splash(_ enabled: Bool) -> some View { modifier(Splash(playing: enabled && !Splash.played)) }
}

struct Splash: ViewModifier {
    /// Sekali tiap app dijalankan; membuka lagi jendelanya tidak mengulang.
    static var played = false
    /// Saat layar pertama mulai terlihat; gerakan di dalamnya menunggu sampai di sini.
    static var reveal = Date.distantPast

    /// Saat tetes menjadi huruf, huruf mulai meleleh, huruf pecah menjadi kartu, dan selesai (detik).
    nonisolated private static var meet: Double { 0.55 }
    nonisolated private static var leave: Double { 1.70 }
    nonisolated private static var burst: Double { 1.86 }
    nonisolated private static var total: Double { 2.46 }

    @State var playing: Bool
    @State private var start: Date?
    @State private var shown = 0.0
    @State private var skipped = false
    @State private var box = SplashBox()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let active = playing && !reduceMotion
        content
            .opacity(active ? shown : 1)
            .blur(radius: active ? (1 - shown) * 12 : 0)
            .background { if active { scene } }
            .onPreferenceChange(MeltCardsKey.self) { [box] in box.cards = $0 }
            .overlay {
                if active {
                    Color.clear.contentShape(Rectangle())
                        .onTapGesture { finish() }
                        .accessibilityHidden(true)
                }
            }
            .task { await play() }
    }

    private func play() async {
        guard playing else { return }
        Self.played = true
        guard !reduceMotion else { return playing = false }
        // Belum pasti sampai jendelanya siap; diganti begitu tetes pertama jalan.
        Self.reveal = Date(timeIntervalSinceNow: Self.total)
        // Jendelanya dibuka dulu oleh macOS; tanpa jeda ini tetes pertama tidak terlihat.
        try? await Task.sleep(for: .milliseconds(150))
        guard playing, start == nil else { return }
        start = Date()
        Self.reveal = Date(timeIntervalSinceNow: Self.burst + 0.20)
        // Ditunggu, bukan dijadwalkan dengan `delay`: animasi yang sudah terjadwal tidak bisa
        // dipercepat, jadi layar tetap kosong saat pemilik melewati pembukanya.
        try? await Task.sleep(for: .seconds(Self.burst + 0.20))
        guard playing else { return }
        withAnimation(.easeOut(duration: 0.30)) { shown = 1 }
        try? await Task.sleep(for: .seconds(Self.total - Self.burst - 0.20))
        playing = false
    }

    private func finish() {
        skipped = true
        Self.reveal = Date()
        withAnimation(.easeOut(duration: 0.18)) { shown = 1 } completion: { playing = false }
    }

    private var scene: some View {
        GeometryReader { g in
            let area = g.frame(in: .global)
            TimelineView(.animation) { context in
                let t = start.map { context.date.timeIntervalSince($0) } ?? 0
                Canvas { ctx, size in Self.draw(t, cards: Drops.outer(box.cards, area), size: size, in: ctx) }
                    .opacity(1 - Liquid.smooth(Self.total - 0.08, Self.total, t))
            }
        }
        .opacity(skipped ? 1 - shown : 1)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// Sisi kotak logo; hurufnya sendiri sekitar dua pertiganya.
    nonisolated private static var side: CGFloat { 300 }

    private static func draw(_ t: Double, cards: [MeltCard], size: CGSize, in ctx: GraphicsContext) {
        // Huruf memantul saat tetesnya bertemu, lalu mengerut sedikit sebelum pecah.
        let landed = Liquid.spring(t - meet, response: 0.46, damping: 0.42)
        let scale = side / 100 * Liquid.mix(0.86, 1, landed) * (1 - 0.08 * Liquid.smooth(leave, burst, t))
        let c = CGPoint(x: size.width / 2, y: size.height * 0.46)
        func place(_ p: CGPoint) -> CGPoint { CGPoint(x: c.x + (p.x - 50) * scale, y: c.y + (p.y - 50) * scale) }
        func round(_ p: CGPoint, _ d: CGFloat) -> MeltCard {
            MeltCard(rect: CGRect(x: p.x - d / 2, y: p.y - d / 2, width: d, height: d), radius: d / 2)
        }
        let nodes = NailMark.nodes.map(place), thick = NailMark.stroke * scale

        // Bentuk tajam hanya saat hurufnya diam; selebihnya cair.
        let crisp = Liquid.smooth(meet + 0.22, meet + 0.42, t) * (1 - Liquid.smooth(leave, leave + 0.12, t))
        let still = Liquid.smooth(meet + 0.36, meet + 0.56, t) * (1 - Liquid.smooth(leave - 0.04, leave + 0.10, t))
        let goo = t < burst ? 13 * (1 - still) : 18 * (1 - Liquid.smooth(burst + 0.26, burst + 0.46, t))

        var shapes: [MeltCard] = []
        if t < burst {
            // Tiap tetes datang memutar dari arahnya sendiri ke satu ujung huruf.
            let comers: [(angle: Double, far: Double, size: CGFloat)] = [
                (2.4, 300, 70), (-2.5, 320, 86), (-1.4, 280, 64), (0.8, 290, 92), (-0.3, 300, 74),
            ]
            shapes = zip(comers, nodes).enumerated().map { i, pair in
                let (d, node) = pair, late = 0.05 * Double(i)
                let p = Liquid.smooth(late, meet - 0.10 + late, t)
                let a = d.angle + (1 - p) * 0.9, far = d.far * (1 - p)
                let s = Liquid.mix(d.size, thick, Liquid.smooth(0.6, 1, p)) * Liquid.smooth(late, late + 0.16, t)
                return round(CGPoint(x: node.x + cos(a) * far, y: node.y + sin(a) * far), max(1, s))
            }
        } else {
            // Tiap kartu lahir dari ujung huruf yang paling dekat dengannya.
            var free = nodes
            shapes = cards.enumerated().map { i, card in
                let near = free.indices.min { hypot(free[$0].x - card.rect.midX, free[$0].y - card.rect.midY) < hypot(free[$1].x - card.rect.midX, free[$1].y - card.rect.midY) }
                let from = near.map { free.remove(at: $0) } ?? c
                return Drops.blend(round(from, thick), card, Liquid.spring(t - burst - 0.03 * Double(min(i, 5)), response: 0.34, damping: 0.70))
            }
        }

        // Goresan menjulur dari tiap ujung sampai bertemu di tengah, dan menipis saat pecah.
        let reach = Liquid.smooth(meet - 0.06, meet + 0.20, t)
        let width = thick * (1 - Liquid.smooth(burst, burst + 0.16, t))
        let lift = Liquid.smooth(meet, meet + 0.40, t) * (1 - Liquid.smooth(leave, burst + 0.10, t))
        Drops.draw(shapes, goo: goo, lift: lift, in: ctx) { layer in
            if reach > 0, width > 0.5 {
                var bars = Path()
                for (a, b) in zip(nodes, nodes.dropFirst()) {
                    let half = reach / 2
                    bars.move(to: a); bars.addLine(to: CGPoint(x: Liquid.mix(a.x, b.x, half), y: Liquid.mix(a.y, b.y, half)))
                    bars.move(to: b); bars.addLine(to: CGPoint(x: Liquid.mix(b.x, a.x, half), y: Liquid.mix(b.y, a.y, half)))
                }
                layer.stroke(bars, with: .color(Theme.base), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
            }
            if crisp > 0 {
                let fit = CGAffineTransform(translationX: c.x - 50 * scale, y: c.y - 50 * scale).scaledBy(x: scale, y: scale)
                layer.fill(NailMark.letter.applying(fit), with: .color(Theme.base.opacity(crisp)))
            }
        }

        // Tetes coral datang terakhir, membal sedikit, lalu masuk ke huruf saat meleleh.
        let came = Liquid.spring(t - meet - 0.26, response: 0.42, damping: 0.60), sinks = Liquid.smooth(leave, burst, t)
        let d = NailMark.dropSize * scale * min(1, max(0, came * 2)) * (1 - sinks)
        if d > 1 {
            let home = place(NailMark.drop), end = nodes[4]
            let at = CGPoint(x: Liquid.mix(home.x, end.x, sinks) + (1 - came) * 150, y: Liquid.mix(home.y, end.y, sinks) - (1 - came) * 130)
            var coral = ctx
            coral.addFilter(.shadow(color: Theme.shade, radius: 7, x: 6, y: 6))
            coral.addFilter(.shadow(color: Theme.light, radius: 6, x: -5, y: -5))
            coral.fill(Path(ellipseIn: round(at, d).rect), with: .color(Theme.coral))
        }
    }
}

/// Kartu layar pertama. Kelas biasa, supaya laporan kartunya tidak menggambar ulang app.
private nonisolated final class SplashBox: @unchecked Sendable { var cards: [MeltCard] = [] }
