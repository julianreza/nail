import SwiftUI

extension View {
    /// Pembuka saat Nail baru dijalankan: tetes hijau laut menghantam permukaan dan membanjiri
    /// jendela, logo N muncul dari dalamnya, banjirnya tersedot menjadi tetes di ujung huruf,
    /// lalu huruf itu pecah menjadi kartu-kartu layar pertama. Klik di mana saja melewatinya.
    func splash(_ enabled: Bool) -> some View { modifier(Splash(playing: enabled && !Splash.played)) }
}

struct Splash: ViewModifier {
    /// Sekali tiap app dijalankan; membuka lagi jendelanya tidak mengulang.
    static var played = false
    /// Saat layar pertama mulai terlihat; gerakan di dalamnya menunggu sampai di sini.
    static var reveal = Date.distantPast

    /// Saat tetes menghantam, banjir penuh, mulai tersedot, tinggal satu tetes, huruf
    /// mengerut, huruf pecah menjadi kartu, dan selesai (detik).
    nonisolated private static var hit: Double { 0.46 }
    nonisolated private static var full: Double { 1.02 }
    nonisolated private static var drain: Double { 1.28 }
    nonisolated private static var dry: Double { 1.84 }
    nonisolated private static var leave: Double { 2.42 }
    nonisolated private static var burst: Double { 2.62 }
    nonisolated private static var total: Double { 3.40 }
    /// Isi layar pertama mulai terlihat sekian detik sesudah hurufnya pecah.
    nonisolated private static var settle: Double { 0.24 }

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
        Self.reveal = Date(timeIntervalSinceNow: Self.burst + Self.settle)
        // Ditunggu, bukan dijadwalkan dengan `delay`: animasi yang sudah terjadwal tidak bisa
        // dipercepat, jadi layar tetap kosong saat pemilik melewati pembukanya.
        try? await Task.sleep(for: .seconds(Self.burst + Self.settle))
        guard playing else { return }
        withAnimation(.easeOut(duration: 0.30)) { shown = 1 }
        try? await Task.sleep(for: .seconds(Self.total - Self.burst - Self.settle))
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
                    .opacity(1 - Liquid.smooth(Self.total - 0.10, Self.total, t))
            }
        }
        // Banjirnya juga menutup bagian di balik tombol jendela.
        .ignoresSafeArea()
        .opacity(skipped ? 1 - shown : 1)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    // MARK: Gambar

    /// Sisi banjir yang gelap dan terang, untuk riak dan huruf di atas banjir.
    private static let deep = Color(hex: 0x1A7C74), glow = Color(hex: 0x9CE8E0)

    /// Logo pada satu ukuran; `scale` adalah besar satu satuan kotak 100 × 100-nya.
    private struct Letter {
        let center: CGPoint, scale: CGFloat
        func place(_ p: CGPoint) -> CGPoint { CGPoint(x: center.x + (p.x - 50) * scale, y: center.y + (p.y - 50) * scale) }
        var nodes: [CGPoint] { NailMark.nodes.map(place) }
        var thick: CGFloat { NailMark.stroke * scale }
        /// Kanvas dalam satuan logo. Bentuk hurufnya sendiri tidak ditransformasi: ratusan
        /// lekuknya makan 7 milidetik tiap kali, hampir satu bingkai penuh.
        func fit(_ ctx: inout GraphicsContext) {
            ctx.translateBy(x: center.x - 50 * scale, y: center.y - 50 * scale)
            ctx.scaleBy(x: scale, y: scale)
        }
        var bars: Path { Path { $0.addLines(nodes) } }
        var pen: StrokeStyle { StrokeStyle(lineWidth: thick, lineCap: .round, lineJoin: .round) }
    }

    private static func draw(_ t: Double, cards: [MeltCard], size: CGSize, in context: GraphicsContext) {
        let mid = CGPoint(x: size.width / 2, y: size.height * 0.46)
        // Jarak ke sudut terjauh: banjir dan riaknya harus sampai ke sana di jendela seukuran apa pun.
        let reach = hypot(mid.x, size.height - mid.y), wide = reach / 870
        var ctx = context
        let jolt = shake(t)
        ctx.translateBy(x: jolt.width, y: jolt.height)
        func wave(_ since: Double, speed: Double, length: Double, _ strength: Double) {
            ripple(ctx, at: mid, t - since, speed: speed * wide, length: length, strength: strength, reach: reach)
        }
        // Selama banjirnya menutup seluruh jendela, riak di bawahnya tidak terlihat.
        let covered = t > full && t < drain + 0.08

        // Gerimis kecil mendahului tetes besarnya.
        for (x, y, late) in [(0.23, 0.28, 0.12), (0.78, 0.71, 0.22), (0.70, 0.21, 0.31), (0.29, 0.77, 0.39)] {
            let at = CGPoint(x: size.width * x, y: size.height * y), p = (t - late + 0.22) / 0.22
            if !covered { ripple(ctx, at: at, t - late, speed: 620, length: 46, strength: 0.75, reach: reach) }
            if p > 0, p < 1 { coral(ctx, CGPoint(x: at.x, y: at.y - 260 * (1 - p * p)), 26 * (1 - 0.4 * p), wide: 0.8, height: 1 - p) }
        }
        if !covered { wave(hit, speed: 1500, length: 150, 1.5) }
        wave(dry, speed: 1300, length: 110, 1.1)
        wave(burst, speed: 1700, length: 150, 1.5)

        if t < hit {
            let p = max(0, t / hit)
            return coral(ctx, CGPoint(x: mid.x, y: Liquid.mix(-170, mid.y, p * p)), 150, wide: 1 - 0.28 * p, height: 1 - p * p)
        }

        // Huruf membal keluar dari banjir, tersentak saat banjirnya habis, lalu mengerut
        // dalam-dalam seperti menarik napas sebelum pecah.
        let rise = Liquid.spring(t - 0.92, response: 0.50, damping: 0.38)
        let kick = t > dry ? 0.10 * exp(-6 * (t - dry)) * sin((t - dry) * 24) : 0
        let letter = Letter(center: mid, scale: 3.5 * (Liquid.mix(0.05, 1, rise) + kick) * (1 - 0.26 * Liquid.smooth(leave, burst, t)))
        if t >= burst { return shatter(ctx, letter, cards, t - burst, wide: wide) }

        if t < dry {
            flood(ctx, t, mid: mid, home: Letter(center: mid, scale: 3.5).place(NailMark.drop), reach: reach)
            // Permukaan banjirnya sendiri ikut beriak.
            var surface = ctx
            surface.opacity = min(Liquid.smooth(full - 0.22, full, t), 1 - Liquid.smooth(drain + 0.12, drain + 0.36, t))
            if surface.opacity > 0 {
                ripple(surface, at: mid, t - hit - 0.10, speed: 1500 * wide, length: 150, strength: 0.9, reach: reach, light: glow, shade: deep)
                ripple(surface, at: mid, t - 0.96, speed: 1300 * wide, length: 100, strength: 0.9, reach: reach, light: glow, shade: deep)
            }
        }
        if t > 0.92 { draw(letter, t, in: ctx) }
        if t >= dry {
            let sink = Liquid.smooth(leave, burst, t), since = t - dry
            let at = letter.place(NailMark.drop), end = letter.nodes[4]
            coral(ctx, CGPoint(x: Liquid.mix(at.x, end.x, sink), y: Liquid.mix(at.y, end.y, sink)), NailMark.dropSize * letter.scale * (1 - sink),
                  wide: 1 + 0.42 * exp(-7 * since) * sin(since * 27))
        }
    }

    /// Jendelanya terguncang saat tetes menghantam dan saat huruf pecah.
    private static func shake(_ t: Double) -> CGSize {
        [(hit, 20.0), (burst, 11.0)].reduce(into: CGSize.zero) { sum, blow in
            let since = t - blow.0
            guard since > 0 else { return }
            sum.width += blow.1 * 0.55 * exp(-9 * since) * sin(since * 62)
            sum.height += blow.1 * exp(-8 * since) * cos(since * 55)
        }
    }

    /// Angka acak yang tetap untuk butiran ke-`i`, supaya tiap bingkai menggambar butiran yang sama.
    private static func chance(_ i: Int, _ kind: Double) -> Double {
        let v = sin(Double(i) * 127.1 + kind * 311.7) * 43758.5453
        return v - v.rounded(.down)
    }

    private static func circle(_ p: CGPoint, _ d: CGFloat) -> CGRect { CGRect(x: p.x - d / 2, y: p.y - d / 2, width: d, height: d) }

    /// Riak yang menyebar dari `c`: kemiringan permukaannya digambar cincin demi cincin dan
    /// disinari dari kiri atas, seperti semua permukaan app.
    private static func ripple(_ ctx: GraphicsContext, at c: CGPoint, _ t: Double, speed: Double, length: Double, strength: Double, reach: Double,
                               light: Color = Theme.light, shade: Color = Theme.shade) {
        guard t > 0, t < 1.5 else { return }
        let front = speed * t * (1 - 0.16 * t), step = max(2.5, length / 36), fade = 1 - Liquid.smooth(0.9, 1.5, t)
        // Warna app bergantung pada terang-gelap; dihitung sekali di sini, bukan untuk tiap cincin.
        let light = Color(light.resolve(in: ctx.environment)), shade = Color(shade.resolve(in: ctx.environment))
        // Cincin yang melewati sudut terjauh sudah di luar jendela.
        let edge = reach + hypot(c.x - ctx.clipBoundingRect.midX, c.y - ctx.clipBoundingRect.midY)
        for r in stride(from: max(step, front - length * 3.4), to: min(front, edge), by: step) {
            let x = (front - r) / length
            let slope = sin(2 * .pi * x) * exp(-x * 0.75) * Liquid.smooth(0, 0.25, x) * strength * exp(-r / (reach * 1.03)) * fade
            let a = min(1, abs(slope) * 1.25)
            guard a > 0.015 else { continue }
            let near = (slope > 0 ? light : shade).opacity(a), far = (slope > 0 ? shade : light).opacity(a), k = r * 0.7071
            ctx.stroke(Path(ellipseIn: circle(c, 2 * r)), with: .linearGradient(
                Gradient(stops: [.init(color: near, location: 0), .init(color: near.opacity(0), location: 0.5),
                                 .init(color: far.opacity(0), location: 0.5), .init(color: far, location: 1)]),
                startPoint: CGPoint(x: c.x - k, y: c.y - k), endPoint: CGPoint(x: c.x + k, y: c.y + k)), lineWidth: step + 0.6)
        }
    }

    /// Satu tetes berwarna aksen. Makin tinggi (`height` 0 sampai 1), makin jauh bayangannya.
    private static func coral(_ context: GraphicsContext, _ p: CGPoint, _ d: CGFloat, wide: CGFloat = 1, height: Double = 0) {
        guard d > 1 else { return }
        var ctx = context
        ctx.addFilter(.shadow(color: Theme.shade.opacity(1 - 0.35 * height), radius: 7 + 20 * height, x: 6 + 40 * height, y: 6 + 46 * height))
        ctx.addFilter(.shadow(color: Theme.light.opacity(1 - height), radius: 6, x: -5, y: -5))
        ctx.fill(Path(ellipseIn: CGRect(x: p.x - d * wide / 2, y: p.y - d / wide / 2, width: d * wide, height: d / wide)), with: .color(Theme.coral))
    }

    /// Banjir meledak dari titik jatuh sampai menutup jendela, lalu tersedot berputar ke `home`.
    private static func flood(_ context: GraphicsContext, _ t: Double, mid: CGPoint, home: CGPoint, reach: Double) {
        var ctx = context
        ctx.addFilter(.shadow(color: Theme.shade, radius: 16, x: 12, y: 12))
        ctx.addFilter(.shadow(color: Theme.light, radius: 12, x: -8, y: -8))
        ctx.addFilter(.alphaThreshold(min: 0.5, color: Theme.coral))
        ctx.addFilter(.blur(radius: Liquid.mix(15, 5, Liquid.smooth(drain + 0.2, dry, t))))
        var body = Path(), beads = Path()
        func bead(_ c: CGPoint, _ angle: Double, _ far: Double, _ d: Double) {
            beads.addEllipse(in: circle(CGPoint(x: c.x + cos(angle) * far, y: c.y + sin(angle) * far), d))
        }
        if t < drain {
            let since = t - hit, p = min(1, since / (full - hit)), flown = 1 - pow(1 - min(1, since / 0.30), 2)
            let r = 75 + reach * 1.67 * (0.42 * (1 - pow(1 - p, 3)) + 0.58 * p * p * p)
            body = puddle(mid, r, rough: 0.42 * Liquid.smooth(0, 0.25, p), turn: 0.25 * p, twist: 0)
            for i in 0..<30 {
                bead(mid, Double(i) / 30 * 2 * .pi + chance(i, 1) * 0.2, r * 0.9 + (140 + 330 * chance(i, 2)) * flown, 24 + 58 * chance(i, 3))
            }
        } else {
            let d = Liquid.smooth(drain, dry, t), pull = Liquid.smooth(0.25, 0.9, d)
            let c = CGPoint(x: Liquid.mix(mid.x, home.x, pull), y: Liquid.mix(mid.y, home.y, pull))
            let r = NailMark.dropSize * 3.5 / 2 + reach * 1.73 * pow(1 - d, 1.7)
            let twist = Liquid.smooth(0, 0.25, d) * (1 - Liquid.smooth(0.80, 1, d))
            body = puddle(c, r, rough: 0.05 * (1 - d), turn: 5.2 * d, twist: twist)
            for i in 0..<14 {
                bead(c, Double(i) / 14 * 2 * .pi + 6.5 * d + chance(i, 1), (r + 230 * chance(i, 2) + 60) * (1 - Liquid.smooth(0.55, 0.97, d)),
                     (22 + 40 * chance(i, 3)) * (1 - Liquid.smooth(0.8, 1, d)))
            }
        }
        ctx.drawLayer { [body, beads] layer in
            layer.fill(body, with: .color(Theme.coral))
            layer.fill(beads, with: .color(Theme.coral))
        }
    }

    /// Tepi cairan: bergelombang sebesar `rough`; `twist` menariknya menjadi tiga lengan pusaran.
    private static func puddle(_ c: CGPoint, _ r: Double, rough: Double, turn: Double, twist: Double) -> Path {
        Path { path in
            path.addLines((0..<300).map { i in
                let a = Double(i) / 300 * 2 * .pi, arm = twist * sin(3 * a)
                let lobe = 0.55 * sin(5 * a + 0.6) + 0.30 * sin(8 * a + 2.3) + 0.15 * sin(13 * a + 1.1)
                let far = r * (1 + rough * lobe + 0.30 * arm), angle = a + turn - 0.85 * arm
                return CGPoint(x: c.x + cos(angle) * far, y: c.y + sin(angle) * far)
            })
            path.closeSubpath()
        }
    }

    private static func draw(_ letter: Letter, _ t: Double, in context: GraphicsContext) {
        // Bentuk tajam hanya saat hurufnya diam; selebihnya cair.
        let crisp = Liquid.smooth(1.16, 1.34, t) * (1 - Liquid.smooth(leave, leave + 0.12, t))
        // Di atas banjir bayangannya ikut warna banjir; sesudah surut kembali ke warna permukaan.
        let wet = 1 - Liquid.smooth(drain + 0.25, drain + 0.45, t)
        let shade = Theme.shade.mix(with: deep, by: wet)
        var ctx = context
        ctx.addFilter(.shadow(color: shade, radius: 12 + 6 * wet, x: 10 + 4 * wet, y: 10 + 4 * wet))
        ctx.addFilter(.shadow(color: Theme.light.mix(with: glow, by: wet), radius: 10, x: -8, y: -8))
        // Sisi yang sejajar arah cahaya tidak mendapat bayangan; tepi tipis ini menjaganya.
        ctx.addFilter(.shadow(color: shade, radius: 2.5, x: 0.5, y: 0.5))
        if crisp < 1 {
            ctx.addFilter(.alphaThreshold(min: 0.5, color: Theme.base))
            ctx.addFilter(.blur(radius: max(0.5, 13 * (1 - crisp))))
        }
        ctx.drawLayer { layer in
            if crisp < 1 { layer.stroke(letter.bars, with: .color(Theme.base), style: letter.pen) }
            if crisp > 0 {
                letter.fit(&layer)
                layer.fill(NailMark.letter, with: .color(Theme.base.opacity(crisp)))
            }
        }

        // Kilau yang menyapu hurufnya sekali.
        let p = (t - 1.92) / 0.46
        guard p > 0, p < 1 else { return }
        var shine = context
        letter.fit(&shine)
        let x = Liquid.mix(-24, 124, p), beam = Theme.light.opacity(0.95 * sin(.pi * p))
        shine.fill(NailMark.letter, with: .linearGradient(Gradient(colors: [beam.opacity(0), beam, beam.opacity(0)]),
                                                          startPoint: CGPoint(x: x - 20, y: 40), endPoint: CGPoint(x: x + 20, y: 60)))
    }

    /// Huruf pecah: tiap kartu lahir dari ujung huruf terdekat, yang dekat lebih dulu,
    /// dan butiran banjirnya terlempar ke luar jendela.
    private static func shatter(_ ctx: GraphicsContext, _ letter: Letter, _ cards: [MeltCard], _ t: Double, wide: Double) {
        let c = letter.center, thick = letter.thick, nodes = letter.nodes
        let shapes = cards.map { card in
            let to = CGPoint(x: card.rect.midX, y: card.rect.midY)
            let from = nodes.min { hypot($0.x - to.x, $0.y - to.y) < hypot($1.x - to.x, $1.y - to.y) } ?? c
            let late = min(0.22, hypot(to.x - c.x, to.y - c.y) / (3600 * wide))
            return Drops.blend(MeltCard(rect: circle(from, thick), radius: thick / 2), card, Liquid.spring(t - late, response: 0.40, damping: 0.64))
        }
        let left = 1 - Liquid.smooth(0, 0.18, t)
        Drops.draw(shapes, goo: 18 * (1 - Liquid.smooth(0.26, 0.50, t)), in: ctx) { layer in
            var pen = letter.pen
            pen.lineWidth *= left
            if pen.lineWidth > 0.5 { layer.stroke(letter.bars, with: .color(Theme.base), style: pen) }
        }
        for i in 0..<26 {
            let a = Double(i) / 26 * 2 * .pi + chance(i, 7) * 0.3, far = (520 + 900 * chance(i, 8)) * wide * (1 - exp(-3.4 * t))
            coral(ctx, CGPoint(x: c.x + cos(a) * far, y: c.y + sin(a) * far + 300 * t * t),
                  (12 + 30 * chance(i, 9)) * (1 - Liquid.smooth(0.30, 0.62, t)), height: 0.5 * (1 - Liquid.smooth(0, 0.6, t)))
        }
    }
}

/// Kartu layar pertama. Kelas biasa, supaya laporan kartunya tidak menggambar ulang app.
private nonisolated final class SplashBox: @unchecked Sendable { var cards: [MeltCard] = [] }
