import NailCore
import SwiftUI

/// Tetes, maskot Nail: tetes hijau laut dari logo yang berwajah, dengan dua butiran tangan.
///
/// Selesai kembali tenang setelah melompat; lambaian Butuh Anda berhenti dan wajahnya tetap.
struct Tetes: View {
    let mood: Mood
    let size: CGFloat
    /// Muncul sebagai tetes yang jatuh lalu bangkit.
    var enters = false
    /// Nilai yang berubah mengulang geraknya dari awal.
    var pulse = 0

    init(_ mood: Mood, size: CGFloat, enters: Bool = false, pulse: Int = 0) {
        (self.mood, self.size, self.enters, self.pulse) = (mood, size, enters, pulse)
    }

    /// Bagian kotak gambar 400 × 400 yang terisi saat berdiri; lompatannya boleh lewat.
    private static let standing = 300.0
    /// Lama gerak yang heboh; sesudahnya cukup 30 gambar per detik.
    private static let lively = 5.0

    @State private var clock = TetesClock()
    @State private var isLively = true
    @State private var run = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.appearsActive) private var appearsActive

    private var isStill: Bool { reduceMotion || Capture.isOffscreen }
    /// Sama seperti tetes dashboard: di belakang, geraknya selesai dulu lalu berhenti.
    private var isPaused: Bool { isStill || !(appearsActive || isLively) }

    var body: some View {
        let box = size * 400 / Self.standing
        TimelineView(.animation(minimumInterval: isLively ? nil : 1.0 / 30, paused: isPaused)) { context in
            Canvas { ctx, _ in
                ctx.scaleBy(x: size / Self.standing, y: size / Self.standing)
                if isStill {
                    TetesDrawing.draw(mood, since: TetesDrawing.still(mood), before: nil, in: ctx)
                } else {
                    clock.step(to: context.date)
                    guard let start = clock.start else { return }
                    TetesDrawing.draw(clock.mood, since: clock.time - start, before: clock.before,
                                      enter: enters && clock.before == nil ? clock.time - start : nil, in: ctx)
                }
            }
        }
        .frame(width: box, height: box)
        // Lantainya di bawah tengah kotak gambar.
        .offset(y: -12 * size / Self.standing)
        .frame(width: size, height: size)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task {
            // Yang jatuh menunggu sampai lelehan layar atau splash selesai.
            if enters {
                try? await Task.sleep(for: .seconds(0.42))
                while Date() < Splash.reveal, !Task.isCancelled { try? await Task.sleep(for: .milliseconds(30)) }
            }
            guard clock.start == nil else { return }
            clock.begin(mood)
            play()
        }
        .onChange(of: mood) { turn() }
        .onChange(of: pulse) { turn() }
    }

    private func turn() {
        guard clock.start != nil else { return }
        clock.change(to: mood)
        play()
    }

    private func play() {
        run += 1
        let mine = run
        isLively = true
        Task { @MainActor in
            if clock.mood == .done {
                try? await Task.sleep(for: .seconds(TetesDrawing.cheer))
                guard mine == run else { return }
                clock.change(to: .idle)
            }
            try? await Task.sleep(for: .seconds(Self.lively))
            if mine == run { isLively = false }
        }
    }
}

/// Waktu Tetes sendiri: berhenti saat gambarnya dijeda, jadi geraknya tidak melompat.
private final class TetesClock {
    private(set) var time = 0.0
    private(set) var mood = Mood.idle
    private(set) var start: Double?
    /// Suasana dan sikap badan yang terlihat tepat sebelum suasana ini.
    private(set) var before: (mood: Mood, pose: Pose)?
    private var last: Date?

    func step(to now: Date) {
        if let last { time += min(max(now.timeIntervalSince(last), 0), 0.1) }
        last = now
    }
    func begin(_ mood: Mood) { (self.mood, start) = (mood, time) }
    func change(to next: Mood) {
        before = (mood, TetesDrawing.pose(mood, since: time - (start ?? time), before: before))
        begin(next)
    }
}

/// Satu sikap badan. Semua titik relatif terhadap tengah alas; y ke atas.
private nonisolated struct Pose: Sendable {
    var w = 104.0, h = 262.0, lean = 16.0
    /// 0 berujung lancip, 1 berpuncak bulat seperti genangan.
    var dome = 0.0
    var puddle = 0.0
    var lift = 0.0
    var left = CGPoint(x: -142, y: 88), right = CGPoint(x: 142, y: 88)
    var hand = 19.0
    var faceY = 104.0, lookX = 0.0, lookY = 0.0

    static func mix(_ a: Pose, _ b: Pose, _ p: Double) -> Pose {
        func m(_ x: Double, _ y: Double) -> Double { x + (y - x) * p }
        func m(_ x: CGPoint, _ y: CGPoint) -> CGPoint { CGPoint(x: m(x.x, y.x), y: m(x.y, y.y)) }
        return Pose(w: m(a.w, b.w), h: m(a.h, b.h), lean: m(a.lean, b.lean), dome: min(1, max(0, m(a.dome, b.dome))),
                    puddle: a.puddle + (b.puddle - a.puddle) * min(1, max(0, p * 1.3)), lift: max(0, m(a.lift, b.lift)), left: m(a.left, b.left), right: m(a.right, b.right),
                    hand: max(0, m(a.hand, b.hand)), faceY: m(a.faceY, b.faceY), lookX: m(a.lookX, b.lookX), lookY: m(a.lookY, b.lookY))
    }

    /// Gepeng (positif) atau memanjang (negatif) dengan volume yang tetap.
    mutating func squash(_ s: Double) { h *= 1 - s; w *= 1 + s * 0.6; faceY *= 1 - s * 0.7 }
}

/// Semua ukuran di kotak 400 × 400.
private enum TetesDrawing {
    static let passing = 0.95
    /// Lama melompat gembira (empat lompatan) dan melambai (tiga lompatan).
    static let cheer = 4.2, call = 4.5

    /// Saat yang mewakili tiap suasana untuk gambar diam.
    static func still(_ mood: Mood) -> Double {
        switch mood {
        case .idle, .failed: 0
        case .working: 4.275
        case .waiting: 10
        case .done: 0.36
        }
    }

    static func pose(_ mood: Mood, _ t: Double) -> Pose {
        var p = Pose()
        switch mood {
        case .idle:
            let breath = sin(t * 2.1)
            p.squash(0.016 * breath)
            p.lean = 16 + 9 * sin(t * 1.05)
            p.left.y += 7 * sin(t * 2.1 - 0.7); p.right.y += 7 * sin(t * 2.1 - 1.1)
            // Sesekali melirik.
            let look = Liquid.smooth(1.0, 1.2, t.truncatingRemainder(dividingBy: 4)) - Liquid.smooth(2.0, 2.2, t.truncatingRemainder(dividingBy: 4))
            p.lookX = 9 * look
        case .working:
            let c = pass(t)
            p.h = 240; p.w = 106; p.faceY = 98
            p.lean = 30 * -cos(c.x * .pi) * 0.9
            p.squash(0.035 * cos(t / passing * 2 * .pi))
            p.left = CGPoint(x: -146, y: 92 - 16 * bump(c.x)); p.right = CGPoint(x: 146, y: 92 - 16 * bump(1 - c.x))
            p.lookX = 13 * (c.x * 2 - 1); p.lookY = 9 * sin(c.x * .pi)
        case .waiting:
            let c = t.truncatingRemainder(dividingBy: 1.5)
            let wave = 1 - Liquid.smooth(call - 0.6, call, t)
            p.h = 292; p.w = 97; p.faceY = 116; p.lean = 6 * sin(t * 9) * wave + 7 * sin(t * 1.05) * (1 - wave)
            p.right = CGPoint(x: 142 + 17 * sin(t * 13) * wave, y: 206 + 5 * cos(t * 13) * wave + 5 * sin(t * 2.1) * (1 - wave))
            p.left = CGPoint(x: -128, y: 74)
            p.lookY = 7
            if t < call { hop(&p, c, height: 26) } else { p.squash(0.016 * sin(t * 2.1)) }
        case .done:
            let c = t.truncatingRemainder(dividingBy: 1.05)
            p.h = 254; p.lean = 12 * sin(t * 6)
            hop(&p, c, height: 74)
            let up = p.lift / 74
            p.left = CGPoint(x: -140, y: 120 + 84 * up); p.right = CGPoint(x: 140, y: 120 + 84 * up)
        case .failed:
            p.h = 116 + 4 * sin(t * 1.5); p.w = 98; p.dome = 1; p.puddle = 1; p.lean = 0; p.faceY = 62
            p.left = CGPoint(x: -70, y: 24); p.right = CGPoint(x: 70, y: 24); p.hand = 10; p.lookY = -4
        }
        return p
    }

    private static func bump(_ x: Double) -> Double { max(0, 1 - x / 0.18) }
    /// Kartu yang dioper: x 0 di tangan kiri, 1 di tangan kanan.
    private static func pass(_ t: Double) -> (x: Double, up: Double) {
        let c = t / passing, n = floor(c), f = Liquid.smooth(0.12, 0.88, c - n)
        return (n.truncatingRemainder(dividingBy: 2) == 0 ? f : 1 - f, sin(f * .pi))
    }
    private static func hop(_ p: inout Pose, _ c: Double, height: Double) {
        let crouch = 0.16, air = 0.46
        if c < crouch { p.squash(0.15 * sin(c / crouch * .pi / 2)) }
        else if c < crouch + air {
            let u = (c - crouch) / air
            p.lift = height * 4 * u * (1 - u)
            p.squash(-0.09 * abs(1 - 2 * u))
        } else {
            let u = c - crouch - air
            p.squash(0.17 * exp(-u * 9) * cos(u * 22))
        }
    }

    // MARK: Gambar

    /// `since` detik sejak suasana ini mulai; `before` yang terlihat tepat sebelumnya.
    static func pose(_ mood: Mood, since t: Double, before: (mood: Mood, pose: Pose)?) -> Pose {
        let now = pose(mood, t)
        guard let before, t < 1.6 else { return now }
        let melts = mood == .failed || before.mood == .failed
        return .mix(before.pose, now, Liquid.spring(t, response: melts ? 0.62 : 0.42, damping: melts ? 0.62 : 0.55))
    }

    static func body(_ p: Pose, base: CGPoint) -> Path {
        func at(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: base.x + x, y: base.y - y) }
        let belly = min(p.w * 0.94, p.h * 0.55), rise = p.h - belly
        func side(_ s: Double, _ path: inout Path, down: Bool) {
            let tip = at(p.lean, p.h), mid = at(s * p.w, belly), foot = at(0, 0)
            let t1 = at(p.lean * (1 - 0.5) + s * (p.w * 0.60 * p.dome + 6 * (1 - p.dome)), p.h - rise * 0.42 * (1 - p.dome))
            let t2 = at(s * p.w, belly + rise * (0.42 + 0.14 * p.dome))
            let b1 = at(s * p.w, belly * 0.40), b2 = at(s * p.w * 0.60, 0)
            if down { path.addCurve(to: mid, control1: t1, control2: t2); path.addCurve(to: foot, control1: b1, control2: b2) }
            else { path.addCurve(to: mid, control1: b2, control2: b1); path.addCurve(to: tip, control1: t2, control2: t1) }
        }
        var path = Path()
        path.move(to: at(p.lean, p.h))
        side(1, &path, down: true); side(-1, &path, down: false)
        path.closeSubpath()
        return path
    }

    static func draw(_ mood: Mood, since t: Double, before: (mood: Mood, pose: Pose)?, enter: Double? = nil, in ctx: GraphicsContext) {
        var p = pose(mood, since: t, before: before)
        var falling: CGPoint?
        if let enter {
            // Masuk: setetes jatuh, gepeng, lalu bangkit jadi Tetes.
            let land = 0.42
            if enter < land { falling = CGPoint(x: 200, y: 46 + 284 * pow(max(0, enter) / land, 2)) }
            var flat = Pose(); flat.h = 46; flat.w = 128; flat.dome = 1; flat.puddle = 0.8; flat.lean = 0; flat.faceY = 26
            flat.left = CGPoint(x: -70, y: 18); flat.right = CGPoint(x: 70, y: 18); flat.hand = 8
            p = .mix(flat, p, Liquid.spring(enter - land - 0.07, response: 0.50, damping: 0.46))
        }
        let ground = CGPoint(x: 200, y: 352), base = CGPoint(x: 200, y: 352 - p.lift)
        func at(_ q: CGPoint) -> CGPoint { CGPoint(x: base.x + q.x, y: base.y - q.y) }

        if let f = falling {
            // Membesar dari titik, jadi tidak terpotong tepi atas kotak gambarnya.
            let r = 40 * Liquid.smooth(0, 0.16, enter ?? 0)
            guard r > 1 else { return }
            Drops.draw([MeltCard(rect: CGRect(x: f.x - r * 0.86, y: f.y - r * 1.2, width: r * 1.72, height: r * 2.4), radius: r)], goo: 0, lift: 0.5, fill: Theme.coral, domed: true, in: ctx)
            return
        }
        if p.lift > 1 {
            var s = ctx
            s.addFilter(.blur(radius: 5))
            let w = 92 - p.lift * 0.5
            s.fill(Path(ellipseIn: CGRect(x: ground.x - w, y: ground.y + 2, width: w * 2, height: 14)), with: .color(Theme.shade))
        }
        let hands = [p.left, p.right].map { q -> MeltCard in
            let c = at(q), r = p.hand
            return MeltCard(rect: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2), radius: r)
        }
        // Butiran yang lepas saat senang, menyatu lagi dengan badannya.
        var beads: [MeltCard] = []
        if mood == .done {
            let c = t.truncatingRemainder(dividingBy: 1.05) - 0.16
            if c > 0, c < 0.62 {
                let u = c / 0.62
                for (a, r) in [(-0.95, 11.0), (-0.35, 8.0), (0.42, 9.0), (1.0, 12.0)] {
                    let d = 90 + 125 * sin(u * .pi * 0.75), k = r * sin(u * .pi)
                    let c = CGPoint(x: 200 + sin(a) * d, y: 352 - 150 - cos(a) * d + 60 * u * u)
                    if k > 1 { beads.append(MeltCard(rect: CGRect(x: c.x - k, y: c.y - k, width: 2 * k, height: 2 * k), radius: k)) }
                }
            }
        }
        // Permukaannya sama persis dengan tetes di dashboard.
        Drops.draw(hands + beads, goo: 5, lift: 0.5, fill: Theme.coral, domed: true, in: ctx) { layer in
            let shape = body(p, base: base)
            layer.fill(shape, with: .color(Theme.coral))
            layer.stroke(shape, with: .color(Theme.coral), style: StrokeStyle(lineWidth: 12 , lineJoin: .round))
            if p.puddle > 0.02 {
                // Kakinya melandai ke lantai, jadi tampak meleleh dan bukan berdiri di piring.
                let k = p.puddle, w = 50 + 120 * k, top = min(p.h * 0.62, 78 * k)
                let pool = Path {
                    $0.move(to: CGPoint(x: base.x - w, y: base.y))
                    $0.addCurve(to: CGPoint(x: base.x - p.w * 0.94, y: base.y - top), control1: CGPoint(x: base.x - w * 0.80, y: base.y - 9), control2: CGPoint(x: base.x - p.w * 1.02, y: base.y - top * 0.42))
                    $0.addLine(to: CGPoint(x: base.x + p.w * 0.94, y: base.y - top))
                    $0.addCurve(to: CGPoint(x: base.x + w, y: base.y), control1: CGPoint(x: base.x + p.w * 1.02, y: base.y - top * 0.42), control2: CGPoint(x: base.x + w * 0.80, y: base.y - 9))
                    $0.closeSubpath()
                }
                layer.fill(pool, with: .color(Theme.coral))
                layer.stroke(pool, with: .color(Theme.coral), style: StrokeStyle(lineWidth: 12, lineJoin: .round))
            }
        }
        glint(p, base, ctx)
        // Setelah jatuh, matanya baru membuka ketika badannya sudah bangkit.
        let awake = enter.map { Liquid.smooth(0.66, 0.90, $0) } ?? 1
        if awake > 0 { face(mood, t, before?.mood, p, at(CGPoint(x: p.lean * 0.18, y: p.faceY)), awake, ctx) }
        if mood == .working {
            let c = pass(t), arrive = Liquid.smooth(0, 0.25, t)
            let q = at(CGPoint(x: -146 + 292 * c.x, y: 128 + 150 * c.up))
            job(CGPoint(x: q.x, y: q.y), angle: (c.x - 0.5) * 0.7, scale: arrive, ctx)
        }
    }

    private static func glint(_ p: Pose, _ base: CGPoint, _ ctx: GraphicsContext) {
        var g = ctx
        g.opacity = 0.5
        g.translateBy(x: base.x - p.w * 0.50 + p.lean * 0.2, y: base.y - p.h * (0.62 + 0.10 * p.dome))
        g.rotate(by: .degrees(36 + 24 * p.dome))
        g.fill(Path(ellipseIn: CGRect(x: -9, y: -21, width: 18, height: 42 - 12 * p.dome)), with: .color(.white))
    }

    private static func job(_ at: CGPoint, angle: Double, scale: Double, _ ctx: GraphicsContext) {
        guard scale > 0.02 else { return }
        var c = ctx
        c.translateBy(x: at.x, y: at.y); c.rotate(by: .radians(angle)); c.scaleBy(x: scale, y: scale)
        var s = c
        s.addFilter(.shadow(color: Theme.shade, radius: 5, x: 4, y: 4))
        s.fill(Path(roundedRect: CGRect(x: -33, y: -25, width: 66, height: 50), cornerRadius: 14, style: .continuous), with: .color(Theme.knob))
        for (y, w) in [(-8.0, 36.0), (7.0, 22.0)] {
            c.fill(Path(roundedRect: CGRect(x: -18, y: y - 3, width: w, height: 6), cornerRadius: 3), with: .color(Theme.secondary))
        }
    }

    /// Ekspresi berganti di balik kedipan, jadi tidak pernah melompat.
    private static func face(_ mood: Mood, _ t: Double, _ before: Mood?, _ p: Pose, _ c: CGPoint, _ awake: Double, _ ctx: GraphicsContext) {
        let swap = 0.10
        let shown = t < swap ? before ?? mood : mood
        var open = before == nil ? 1 : min(1, abs(t - swap) / swap)
        let blink = (t + 0.6).truncatingRemainder(dividingBy: 2.9)
        if shown != .done, shown != .failed, t > 0.5, blink < 0.18 { open = min(open, abs(blink - 0.09) / 0.09) }
        open = min(open, awake)
        let ink = Theme.onCoral
        let line = StrokeStyle(lineWidth: 8.5, lineCap: .round, lineJoin: .round)
        let gap = 41.0, x = c.x + p.lookX * 0.8, y = c.y - p.lookY * 0.8
        func curve(_ a: CGPoint, _ m: CGPoint, _ b: CGPoint) -> Path { Path { $0.move(to: a); $0.addQuadCurve(to: b, control: m) } }

        for s in [-1.0, 1.0] {
            var e = ctx
            e.translateBy(x: x + s * gap, y: y)
            switch shown {
            case .idle, .working, .waiting:
                let r = shown == .waiting ? 23.0 : 20.0
                e.scaleBy(x: 1, y: max(0.14, open))
                e.fill(Path(ellipseIn: CGRect(x: -14, y: -r, width: 28, height: r * 2)), with: .color(ink))
                if open > 0.5 { e.fill(Path(ellipseIn: CGRect(x: 0 + p.lookX * 0.15, y: -r * 0.62 , width: 10, height: 10)), with: .color(.white)) }
            case .done:
                e.stroke(curve(CGPoint(x: -16, y: 6), CGPoint(x: 0, y: 6 - 27 * open), CGPoint(x: 16, y: 6)), with: .color(ink), style: line)
            case .failed:
                e.stroke(curve(CGPoint(x: -14, y: 0), CGPoint(x: 0, y: 15 * open), CGPoint(x: 14, y: 0)), with: .color(ink), style: line)
                e.stroke(curve(CGPoint(x: -13, y: -17 - s * 5), CGPoint(x: 0, y: -23), CGPoint(x: 13, y: -17 + s * 5)), with: .color(ink), style: StrokeStyle(lineWidth: 7, lineCap: .round))
            }
        }
        var m = ctx
        m.translateBy(x: x, y: y + 33)
        let k = before == nil ? awake : t < swap ? 1 - t / swap * 0.7 : 0.3 + 0.7 * Liquid.spring(t - swap, response: 0.3, damping: 0.5)
        m.scaleBy(x: k, y: k)
        switch shown {
        case .idle: m.stroke(curve(CGPoint(x: -14, y: 0), CGPoint(x: 0, y: 16), CGPoint(x: 14, y: 0)), with: .color(ink), style: line)
        case .working: m.stroke(curve(CGPoint(x: -9, y: 3), CGPoint(x: 0, y: 11), CGPoint(x: 9, y: 3)), with: .color(ink), style: line)
        case .waiting:
            let o = t < call ? 10 + 3 * sin(t * 9) : 10
            m.fill(Path(ellipseIn: CGRect(x: -9, y: -4, width: 18, height: o * 2)), with: .color(ink))
        case .done:
            var grin = curve(CGPoint(x: -20, y: -6), CGPoint(x: 0, y: 40), CGPoint(x: 20, y: -6)); grin.closeSubpath()
            m.fill(grin, with: .color(ink)); m.stroke(grin, with: .color(ink), style: StrokeStyle(lineWidth: 5, lineJoin: .round))
        case .failed: m.stroke(curve(CGPoint(x: -11, y: 5), CGPoint(x: 0, y: -9), CGPoint(x: 11, y: 5)), with: .color(ink), style: line)
        }
    }
}
