import NailCore
import SwiftUI

/// Tetes, maskot Nail: tetes hijau laut dari ubin piksel yang berwajah, dengan dua butiran tangan.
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

    /// Lama gerak yang heboh.
    private static let lively = 5.0

    @State private var clock = TetesClock()
    @State private var isLively = true
    @State private var run = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.appearsActive) private var appearsActive
    @Environment(\.displayScale) private var displayScale

    /// Patah-patah seperti game lama; badannya toh berpindah satu ubin demi satu ubin.
    private static let frame = 1.0 / 12

    private var isStill: Bool { reduceMotion || Capture.isOffscreen }
    /// Sama seperti tetes dashboard: di belakang, geraknya selesai dulu lalu berhenti.
    private var isPaused: Bool { isStill || !(appearsActive || isLively) }

    var body: some View {
        let canvas = TetesDrawing.canvas(size)
        TimelineView(.animation(minimumInterval: Self.frame, paused: isPaused)) { context in
            Canvas { ctx, _ in
                if isStill {
                    TetesDrawing.draw(mood, since: TetesDrawing.still(mood), before: nil, size: size, scale: displayScale, in: ctx)
                } else {
                    clock.step(to: context.date)
                    guard let start = clock.start else { return }
                    TetesDrawing.draw(clock.mood, since: clock.time - start, before: clock.before,
                                      enter: enters && clock.before == nil ? clock.time - start : nil, size: size, scale: displayScale, in: ctx)
                }
            }
        }
        .frame(width: canvas.width, height: canvas.height)
        // Lantainya di bawah tengah kotak gambar.
        .offset(y: -42 * size / TetesDrawing.standing)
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
        if let last { time += min(max(now.timeIntervalSince(last), 0), 0.25) }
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

/// Satu saat dari gerak Tetes, untuk memeriksa geraknya lewat foto.
struct TetesFrame: View {
    let mood: Mood, time: Double, size: CGFloat
    var from: Mood?
    var enter: Double?
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        let canvas = TetesDrawing.canvas(size)
        Canvas { ctx, _ in
            TetesDrawing.draw(mood, since: time, before: from.map { ($0, TetesDrawing.pose($0, TetesDrawing.still($0))) },
                              enter: enter, size: size, scale: displayScale, in: ctx)
        }
        .frame(width: canvas.width, height: canvas.height)
    }
}

/// Bentuknya dihitung cair di kotak 440 × 460, lalu diisi ubin.
private enum TetesDrawing {
    /// Bagian kotak gambar yang terisi saat berdiri; lompatannya boleh lewat.
    static let standing = 300.0
    static func canvas(_ size: CGFloat) -> CGSize { CGSize(width: size * 440 / standing, height: size * 460 / standing) }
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
            // Lebih dalam daripada tetes cair, supaya terbaca dalam ubin.
            p.squash(0.03 * breath)
            p.lean = 16 + 12 * sin(t * 1.05)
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
            if t < call { hop(&p, c, height: 26) } else { p.squash(0.03 * sin(t * 2.1)) }
        case .done:
            let c = t.truncatingRemainder(dividingBy: 1.05)
            p.h = 254; p.lean = 12 * sin(t * 6)
            hop(&p, c, height: 74)
            let up = p.lift / 74
            p.left = CGPoint(x: -140, y: 120 + 84 * up); p.right = CGPoint(x: 140, y: 120 + 84 * up)
        case .failed:
            p.h = 116 + 7 * sin(t * 1.5); p.w = 98; p.dome = 1; p.puddle = 1; p.lean = 0; p.faceY = 62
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

    private static func pool(_ p: Pose, base: CGPoint) -> Path {
        // Kakinya melandai ke lantai, jadi tampak meleleh dan bukan berdiri di piring.
        let k = p.puddle, w = 50 + 120 * k, top = min(p.h * 0.62, 78 * k)
        return Path {
            $0.move(to: CGPoint(x: base.x - w, y: base.y))
            $0.addCurve(to: CGPoint(x: base.x - p.w * 0.94, y: base.y - top), control1: CGPoint(x: base.x - w * 0.80, y: base.y - 9), control2: CGPoint(x: base.x - p.w * 1.02, y: base.y - top * 0.42))
            $0.addLine(to: CGPoint(x: base.x + p.w * 0.94, y: base.y - top))
            $0.addCurve(to: CGPoint(x: base.x + w, y: base.y), control1: CGPoint(x: base.x + p.w * 1.02, y: base.y - top * 0.42), control2: CGPoint(x: base.x + w * 0.80, y: base.y - 9))
            $0.closeSubpath()
        }
    }

    /// Ubin yang tengahnya ada di dalam badan; lantainya di baris 0.
    private static func cells(_ p: Pose, _ cell: Double, padded: Bool = true) -> Set<MascotSprite.Cell> {
        var shapes = [body(p, base: .zero)]
        if p.puddle > 0.02 { shapes.append(pool(p, base: .zero)) }
        if padded { shapes += shapes.map { $0.strokedPath(StrokeStyle(lineWidth: 12, lineJoin: .round)) } }
        let reach = Int(200 / cell), top = Int((p.h + 12) / cell)
        var cells: Set<MascotSprite.Cell> = []
        for row in 0...max(0, top) {
            for column in -reach...reach {
                let at = CGPoint(x: Double(column) * cell, y: -(Double(row) + 0.5) * cell)
                if shapes.contains(where: { $0.contains(at) }) { cells.insert(.init(column, row)) }
            }
        }
        // Puncak yang bulat tidak menyisakan satu ubin seperti ujung tetes.
        if p.dome > 0.5, let highest = cells.map(\.row).max() {
            let peak = cells.filter { $0.row == highest }
            if peak.count < 3 { cells.subtract(peak) }
        }
        return cells
    }

    static func draw(_ mood: Mood, since t: Double, before: (mood: Mood, pose: Pose)?, enter: Double? = nil,
                     size: CGFloat, scale: CGFloat, in ctx: GraphicsContext) {
        let grid = MascotSprite.Grid.fitting(size)
        paint(tiles(mood, since: t, before: before, enter: enter, grid: grid), grid: grid, size: size, scale: scale, in: ctx)
    }

    private static func tiles(_ mood: Mood, since t: Double, before: (mood: Mood, pose: Pose)?, enter: Double?,
                              grid: MascotSprite.Grid) -> [MascotSprite.Cell: MascotSprite.Tone] {
        typealias Cell = MascotSprite.Cell
        let cell = grid.cell
        func n(_ units: Double) -> Int { Int((units / cell).rounded()) }
        var p = pose(mood, since: t, before: before)
        if let enter {
            // Masuk: setetes jatuh, gepeng, lalu bangkit jadi Tetes.
            let land = 0.42
            if enter < land {
                var drop = Pose()
                let grown = Liquid.smooth(0, 0.16, enter)
                (drop.w, drop.h, drop.lean) = (42 * grown, 100 * grown, 0)
                guard grown > 0.2 else { return [:] }
                let up = n(250 * (1 - pow(max(0, enter) / land, 2)))
                return Dictionary(uniqueKeysWithValues: grid.shaded(cells(drop, cell, padded: false)).map { (Cell($0.key.column, $0.key.row + up), $0.value) })
            }
            var flat = Pose(); flat.h = 46; flat.w = 128; flat.dome = 1; flat.puddle = 0.8; flat.lean = 0; flat.faceY = 26
            flat.left = CGPoint(x: -70, y: 18); flat.right = CGPoint(x: 70, y: 18); flat.hand = 8
            p = .mix(flat, p, Liquid.spring(enter - land - 0.07, response: 0.50, damping: 0.46))
        }

        let body = cells(p, cell)
        var tiles = grid.shaded(body)
        // Tangannya hilang ke dalam genangan saat meleleh.
        if p.hand > 14 {
            for hand in [p.left, p.right] {
                let cells = grid.hand(at: Cell(n(hand.x), n(hand.y)))
                for c in cells.subtracting(body) { tiles[c] = cells.contains(Cell(c.column + 1, c.row)) ? .body : .dark }
            }
        }
        let shine = Cell(n(-p.w * 0.5 + p.lean * 0.2), n(p.h * (0.62 + 0.12 * p.dome)))
        for (x, y) in grid == .small ? [(0, 0), (1, 1)] : [(0, 0), (0, 1), (1, 1), (1, 2)] {
            let c = Cell(shine.column + x, shine.row + y)
            if body.contains(c) { tiles[c] = .glint }
        }

        // Setelah jatuh, wajahnya baru muncul ketika badannya sudah bangkit.
        if enter.map({ $0 > 0.78 }) ?? true {
            // Ekspresi berganti di balik kedipan, jadi tidak pernah melompat.
            let swap = 0.10
            let shown = t < swap ? before?.mood ?? mood : mood
            let blink = (t + 0.6).truncatingRemainder(dividingBy: 2.9)
            let shuts = (before != nil && abs(t - swap) < 0.09) || (t > 0.5 && blink < 0.18) || (enter.map { $0 < 0.90 } ?? false)
            let eyes = Cell(n(p.lean * 0.18 + p.lookX * 0.8), n(p.faceY + p.lookY * 0.8))
            for (c, tone) in grid.face(shown, blinking: shuts) {
                let at = Cell(c.column + eyes.column, c.row + eyes.row)
                if body.contains(at) { tiles[at] = tone }
            }
        }

        let up = n(p.lift)
        if up > 0 { tiles = Dictionary(uniqueKeysWithValues: tiles.map { (Cell($0.key.column, $0.key.row + up), $0.value) }) }
        if p.lift > cell * 0.6 {
            let half = (grid == .small ? 4 : 6) - (p.lift > 45 ? 1 : 0)
            for x in -half...half { tiles[Cell(x, -1)] = .shadow }
        }
        // Butiran yang lepas saat senang, menyatu lagi dengan badannya.
        if mood == .done {
            let c = t.truncatingRemainder(dividingBy: 1.05) - 0.16
            if c > 0, c < 0.62 {
                let u = c / 0.62, d = 90 + 125 * sin(u * .pi * 0.75)
                for a in [-0.95, -0.35, 0.42, 1.0] {
                    let bead = Cell(n(sin(a) * d), n(150 + cos(a) * d - 60 * u * u))
                    // Yang menempel di tangan atau badan tampak seperti kotoran.
                    let touches = (-1...1).contains { x in (-1...1).contains { tiles[Cell(bead.column + x, bead.row + $0)] != nil } }
                    if !touches { tiles[bead] = .body }
                }
            }
        }
        if mood == .working, t > 0.12 {
            // Cukup jauh dari mata, dan tidak menyentuh judul di sampingnya.
            let c = pass(t), reach = grid == .small ? 150.0 : 164.0
            let card = Cell(n(-reach + 2 * reach * c.x), n(128 + 150 * c.up)), half = grid == .small ? 2 : 3
            for x in -half...half {
                for y in -2...2 {
                    let written = (y == 1 && abs(x) < half) || (y == -1 && x > -half && x < 1)
                    tiles[Cell(card.column + x, card.row + y)] = written ? .cardInk : .card
                }
            }
        }
        return tiles
    }

    // MARK: Ubin

    private static let seam = Color(hex: 0x17726A), ink = Color(hex: 0x1B1B1E)

    private static func color(_ tone: MascotSprite.Tone) -> Color {
        switch tone {
        case .body: Theme.coral
        case .light: Color(hex: 0x55CABF)
        case .dark: Color(hex: 0x239087)
        case .glint: Color(hex: 0xC9F5EE)
        case .ink: ink
        case .white: .white
        case .card: Theme.jobCard
        case .cardInk: Theme.secondary
        case .shadow: Theme.shade
        }
    }

    /// Ubin timbul di atas alas gelap. Sisi ubinnya pas di piksel layar, jadi selalu tajam.
    private static func paint(_ tiles: [MascotSprite.Cell: MascotSprite.Tone], grid: MascotSprite.Grid, size: CGFloat, scale: CGFloat, in ctx: GraphicsContext) {
        let pixel = 1 / scale, unit = size / standing
        let side = max(2 * pixel, (grid.cell * unit * scale).rounded() * pixel)
        let left = ((220 * unit - side / 2) * scale).rounded() * pixel, floor = (412 * unit * scale).rounded() * pixel
        var paths: [MascotSprite.Tone: Path] = [:]
        var solid = Path()
        for (c, tone) in tiles {
            let tile = CGRect(x: left + CGFloat(c.column) * side, y: floor - CGFloat(c.row + 1) * side, width: side, height: side)
            paths[tone, default: Path()].addRect(tile)
            if tone != .shadow { solid.addRect(tile) }
        }
        ctx.drawLayer { layer in
            layer.addFilter(.shadow(color: Theme.light, radius: side * 0.6, x: -side * 0.45, y: -side * 0.45))
            layer.addFilter(.shadow(color: Theme.shade, radius: side * 0.6, x: side * 0.55, y: side * 0.55))
            layer.fill(solid, with: .color(seam))
        }
        let edge = max(pixel, (side / 8 * scale).rounded(.down) * pixel), round = side / 5
        for tone in MascotSprite.Tone.allCases {
            guard let path = paths[tone] else { continue }
            // Wajah dan bayangannya rata tanpa celah, supaya terbaca di ukuran kecil.
            if tone == .ink || tone == .white || tone == .shadow { ctx.fill(path, with: .color(color(tone))); continue }
            if tone == .card || tone == .cardInk { ctx.fill(path, with: .color(Theme.shade)) }
            var raised = Path(), face = Path()
            for (c, own) in tiles where own == tone {
                let tile = CGRect(x: left + CGFloat(c.column) * side, y: floor - CGFloat(c.row + 1) * side, width: side - edge, height: side - edge)
                raised.addRoundedRect(in: tile, cornerSize: CGSize(width: round, height: round))
                face.addRoundedRect(in: CGRect(x: tile.minX + edge, y: tile.minY + edge, width: tile.width - edge, height: tile.height - edge),
                                    cornerSize: CGSize(width: round * 0.7, height: round * 0.7))
            }
            ctx.fill(raised, with: .color(color(tone)))
            ctx.fill(raised, with: .color(.white.opacity(0.38)))
            ctx.fill(face, with: .color(color(tone)))
        }
    }
}
