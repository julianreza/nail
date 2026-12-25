import SwiftUI

// Gerakan cair: kartu meleleh menjadi satu tetes lalu memantul keluar menjadi kartu
// layar berikutnya, dan penanda pilihan mengalir dari satu tempat ke tempat lain.

nonisolated enum Liquid {
    /// Pegas teredam dari 0 ke 1; boleh lewat sedikit dari 1 lalu kembali.
    static func spring(_ t: Double, response: Double, damping: Double) -> Double {
        guard t > 0 else { return 0 }
        let w = 2 * Double.pi / response, d = w * (1 - damping * damping).squareRoot()
        return 1 - exp(-damping * w * t) * (cos(d * t) + damping * w / d * sin(d * t))
    }
    static func smooth(_ a: Double, _ b: Double, _ t: Double) -> Double {
        let x = min(1, max(0, (t - a) / (b - a)))
        return x * x * (3 - 2 * x)
    }
    static func mix(_ a: CGFloat, _ b: CGFloat, _ p: Double) -> CGFloat { a + (b - a) * p }
}

// MARK: - Layar meleleh

nonisolated struct MeltCard: Equatable, Sendable { var rect: CGRect; var radius: CGFloat }

nonisolated struct MeltCardsKey: PreferenceKey {
    static let defaultValue: [MeltCard] = []
    static func reduce(value: inout [MeltCard], nextValue: () -> [MeltCard]) { value += nextValue() }
}

extension View {
    /// Kartu ini ikut meleleh saat layarnya berganti.
    func meltCard(_ radius: CGFloat) -> some View {
        background {
            GeometryReader { g in
                Color.clear.preference(key: MeltCardsKey.self, value: [MeltCard(rect: g.frame(in: .global), radius: radius)])
            }
        }
    }
    func melts(on key: some Hashable) -> some View { modifier(Melt(key: key)) }
}

/// Tetes yang dipakai bersama oleh pergantian layar dan splash.
enum Drops {
    /// Hanya kartu terluar yang terlihat; kartu di dalam kartu ikut induknya.
    static func outer(_ cards: [MeltCard], _ area: CGRect) -> [MeltCard] {
        let seen = area.insetBy(dx: -30, dy: -30)
        let all = cards.compactMap { c -> MeltCard? in
            let r = c.rect.intersection(seen)
            guard !r.isNull, r.width > 20, r.height > 20 else { return nil }
            return MeltCard(rect: r.offsetBy(dx: -area.minX, dy: -area.minY), radius: c.radius)
        }
        return all.filter { c in !all.contains { $0.rect != c.rect && $0.rect.insetBy(dx: -1, dy: -1).contains(c.rect) } }
    }

    nonisolated static func blend(_ a: MeltCard, _ b: MeltCard, _ p: Double) -> MeltCard {
        MeltCard(rect: CGRect(x: Liquid.mix(a.rect.minX, b.rect.minX, p), y: Liquid.mix(a.rect.minY, b.rect.minY, p),
                              width: max(8, Liquid.mix(a.rect.width, b.rect.width, p)), height: max(8, Liquid.mix(a.rect.height, b.rect.height, p))),
                 radius: max(4, Liquid.mix(a.radius, b.radius, min(1, p))))
    }

    /// Bentuk yang berdekatan menyatu sejauh `goo`; permukaannya timbul seperti kartu.
    /// `more` menggambar bentuk lain ke permukaan yang sama, jadi ikut menyatu. `lift` 0
    /// setinggi kartu; 1 lebih tinggi dan bertepi, untuk bentuk yang harus terbaca sendiri.
    /// `domed` membuat permukaannya cembung: terang di kiri atas, teduh di kanan bawah.
    static func draw(_ shapes: [MeltCard], goo: Double, lift: Double = 0, fill: Color = Theme.base, domed: Bool = false, in context: GraphicsContext, more: (GraphicsContext) -> Void = { _ in }) {
        var ctx = context
        let high = 1 + 0.7 * lift
        ctx.addFilter(.shadow(color: Theme.shade, radius: 7 * high, x: 6 * high, y: 6 * high))
        ctx.addFilter(.shadow(color: Theme.light, radius: 6 * high, x: -5 * high, y: -5 * high))
        // Sisi yang sejajar arah cahaya tidak mendapat bayangan; tepi tipis ini menjaganya.
        if lift > 0 { ctx.addFilter(.shadow(color: Theme.shade.opacity(lift), radius: 2.5, x: 0.5, y: 0.5)) }
        func liquid(_ target: GraphicsContext) {
            var target = target
            if goo > 0.3 {
                target.addFilter(.alphaThreshold(min: 0.5, color: fill))
                target.addFilter(.blur(radius: goo))
            }
            target.drawLayer { layer in
                for s in shapes {
                    layer.fill(Path(roundedRect: s.rect, cornerRadius: min(s.radius, s.rect.width / 2, s.rect.height / 2), style: .continuous), with: .color(fill))
                }
                more(layer)
            }
        }
        guard domed, let first = shapes.first else { return liquid(ctx) }
        let around = shapes.dropFirst().reduce(first.rect) { $0.union($1.rect) }.insetBy(dx: -80, dy: -80)
        // Bayangan dalam mengikuti siluet cairan yang sudah menyatu, bukan tiap lingkarannya:
        // bidang di luar siluet digeser dan dikaburkan, lalu hanya yang jatuh di cairan yang tersisa.
        func rim(_ color: Color, radius: Double, shift: Double, on body: GraphicsContext) {
            var body = body
            body.blendMode = .sourceAtop
            body.addFilter(.blur(radius: radius))
            body.translateBy(x: shift, y: shift)
            body.drawLayer { outside in
                outside.fill(Path(around), with: .color(color))
                outside.blendMode = .destinationOut
                liquid(outside)
            }
        }
        ctx.drawLayer { body in
            liquid(body)
            rim(Theme.coralShade, radius: 16, shift: -14, on: body)
            rim(Theme.coralLight, radius: 11, shift: 9, on: body)
        }
    }
}

/// Kartu terakhir tiap layar. Kelas biasa, supaya menggulir tidak menggambar ulang layar.
/// Hanya dipakai dari pembaruan view, jadi selalu di main thread.
private nonisolated final class MeltBox: @unchecked Sendable {
    /// Kartu layar yang tampil sekarang.
    var latest: [MeltCard] = []
    /// Kartu tiap layar yang pernah tampil, untuk layar yang ditinggalkan.
    var cards: [AnyHashable: [MeltCard]] = [:]
    var area = CGRect.zero
}

private struct Melt<Key: Hashable>: ViewModifier {
    let key: Key
    /// Lama kartu lama berkumpul menjadi satu tetes, dan lama seluruh gerakannya (detik).
    nonisolated static var gather: Double { 0.21 }
    nonisolated static var total: Double { 0.72 }

    @State private var box = MeltBox()
    @State private var from: [MeltCard] = []
    @State private var start: Date?
    @State private var running = false
    @State private var run = 0
    @State private var shown = 1.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .opacity(shown)
            .blur(radius: (1 - shown) * 12)
            .background { if running { drops } }
            .onPreferenceChange(MeltCardsKey.self) { [box, key] in
                box.latest = $0
                box.cards[AnyHashable(key)] = $0
            }
            .onChange(of: key) { old, new in
                guard !reduceMotion else { return }
                run += 1
                let mine = run
                var instant = Transaction()
                instant.disablesAnimations = true
                let leaving = leavingCards(old)
                withTransaction(instant) {
                    from = leaving
                    start = nil; running = true; shown = 0
                }
                // Giliran berikutnya: layar kosongnya harus tergambar dulu. Kalau disatukan,
                // SwiftUI bergerak dari keadaan lama yang masih penuh dan isinya melompat.
                Task { @MainActor in
                    // Layar baru yang kartunya persis sama tidak melapor, jadi dicatat di sini.
                    box.cards[AnyHashable(new)] = box.latest
                    start = Date()
                    withAnimation(.easeOut(duration: 0.26).delay(Self.gather + 0.17)) { shown = 1 }
                    try? await Task.sleep(for: .seconds(Self.total))
                    if mine == run { running = false }
                }
            }
    }

    /// Bentuk yang ditinggalkan. Kalau diklik lagi di tengah lelehan, lanjut dari bentuk
    /// yang sedang terlihat, bukan dari kartu utuh.
    private func leavingCards(_ old: Key) -> [MeltCard] {
        let cards = box.cards[AnyHashable(old)] ?? []
        guard running, let start else { return running ? from : cards }
        let area = box.area
        return Self.shapes(Date().timeIntervalSince(start), from: Drops.outer(from, area), to: Drops.outer(cards, area), size: area.size)
            .map { MeltCard(rect: $0.rect.offsetBy(dx: area.minX, dy: area.minY), radius: $0.radius) }
    }

    private var drops: some View {
        GeometryReader { g in
            let area = g.frame(in: .global)
            let _ = box.area = area
            TimelineView(.animation) { context in
                let t = start.map { context.date.timeIntervalSince($0) } ?? 0
                Canvas { ctx, size in
                    let shapes = Self.shapes(t, from: Drops.outer(from, area), to: Drops.outer(box.latest, area), size: size)
                    let goo = 20 * Liquid.smooth(0, 0.08, t) * (1 - Liquid.smooth(Self.gather + 0.22, Self.gather + 0.40, t))
                    Drops.draw(shapes, goo: goo, in: ctx)
                }
                .opacity(1 - Liquid.smooth(Self.total - 0.08, Self.total, t))
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    nonisolated private static func shapes(_ t: Double, from: [MeltCard], to: [MeltCard], size: CGSize) -> [MeltCard] {
        let c = CGPoint(x: size.width / 2, y: min(size.height * 0.45, 400))
        // Tetesnya tidak diam: sedikit memipih dan memanjang.
        let w = 1 + 0.10 * sin(t * 34), d: CGFloat = 128
        let drop = MeltCard(rect: CGRect(x: c.x - d * w / 2, y: c.y - d / w / 2, width: d * w, height: d / w), radius: d / 2)
        if t < gather {
            guard !from.isEmpty else { return [Drops.blend(MeltCard(rect: CGRect(origin: c, size: .zero), radius: 0), drop, Liquid.smooth(0, gather, t))] }
            return from.enumerated().map { i, card in
                let late = 0.05 * Double(i) / Double(max(1, from.count))
                let x = min(1, max(0, (t - late) / (gather - 0.02 - late)))
                return Drops.blend(card, drop, x * x * (2.2 - 1.2 * x))
            }
        }
        guard !to.isEmpty else { return [Drops.blend(drop, MeltCard(rect: CGRect(origin: c, size: .zero), radius: 0), Liquid.smooth(gather, gather + 0.3, t))] }
        return to.enumerated().map { i, card in
            Drops.blend(drop, card, Liquid.spring(t - gather - 0.03 * Double(min(i, 4)), response: 0.28, damping: 0.70))
        }
    }
}

// MARK: - Penanda mengalir

/// Batang yang ujung depannya sampai lebih dulu dan ujung belakangnya menyusul, dengan
/// pinggang menyempit selama tertarik.
nonisolated struct LiquidSpan: Shape {
    static let duration = 0.95
    /// Pantulan paling jauh melewati tujuan, dalam poin. Pegas memantul sebanding jarak;
    /// tanpa batas, lompatan panjang menggepengkan penanda dan membawanya keluar wadah.
    static let bounce: CGFloat = 8
    var from: CGRect
    var to: CGRect
    var axis: Axis
    var radius: CGFloat
    var progress: Double
    var animatableData: Double { get { progress } set { progress = newValue } }

    static func ends(_ r: CGRect, _ axis: Axis) -> (CGFloat, CGFloat) { axis == .vertical ? (r.minY, r.maxY) : (r.minX, r.maxX) }

    /// `Liquid.mix` yang tidak melewati `b` lebih dari `bounce`.
    private static func mix(_ a: CGFloat, _ b: CGFloat, _ p: Double) -> CGFloat {
        let value = Liquid.mix(a, b, p)
        return b < a ? max(value, b - bounce) : min(value, b + bounce)
    }

    func current() -> CGRect {
        guard progress < 1 else { return to }
        let t = progress * Self.duration
        let lead = Liquid.spring(t, response: 0.30, damping: 0.72)
        let trail = Liquid.spring(t - 0.07, response: 0.46, damping: 0.62)
        let a = Self.ends(from, axis), b = Self.ends(to, axis), forward = b.0 + b.1 >= a.0 + a.1
        let lo = Self.mix(a.0, b.0, forward ? trail : lead), hi = Self.mix(a.1, b.1, forward ? lead : trail)
        let start = min(lo, hi - 8)
        return axis == .vertical
            ? CGRect(x: Self.mix(from.minX, to.minX, trail), y: start, width: Self.mix(from.width, to.width, trail), height: hi - start)
            : CGRect(x: start, y: Self.mix(from.minY, to.minY, trail), width: hi - start, height: Self.mix(from.height, to.height, trail))
    }

    func path(in _: CGRect) -> Path {
        let r = current(), vertical = axis == .vertical
        let long = vertical ? r.height : r.width, cross = vertical ? r.width : r.height
        let rest = max(vertical ? to.height : to.width, vertical ? from.height : from.width)
        let stretch = max(0, long / max(1, rest) - 1)
        let c = min(radius, long / 2, cross / 2)
        guard stretch > 0.04 else { return Path(roundedRect: r, cornerRadius: c, style: .continuous) }
        // Volumenya tetap: makin panjang, makin ramping di tengah.
        // Batang yang masih pendek hampir tidak punya sisi lurus; lekuknya ikut dangkal
        // supaya tidak menjadi takik tajam.
        let waist = min(cross * 0.30, cross * 0.24 * stretch.squareRoot(), max(0, long / 2 - c * 2.1) * 0.5)
        var p = Path()
        // Digambar tegak dulu, lalu diputar kalau arahnya mendatar.
        let W = cross, H = long, h = H / 2
        p.move(to: CGPoint(x: c, y: 0))
        p.addLine(to: CGPoint(x: W - c, y: 0))
        p.addArc(tangent1End: CGPoint(x: W, y: 0), tangent2End: CGPoint(x: W, y: c), radius: c)
        p.addCurve(to: CGPoint(x: W - waist, y: h), control1: CGPoint(x: W, y: c + (h - c) * 0.55), control2: CGPoint(x: W - waist, y: h - (h - c) * 0.45))
        p.addCurve(to: CGPoint(x: W, y: H - c), control1: CGPoint(x: W - waist, y: h + (h - c) * 0.45), control2: CGPoint(x: W, y: H - c - (h - c) * 0.55))
        p.addArc(tangent1End: CGPoint(x: W, y: H), tangent2End: CGPoint(x: W - c, y: H), radius: c)
        p.addLine(to: CGPoint(x: c, y: H))
        p.addArc(tangent1End: CGPoint(x: 0, y: H), tangent2End: CGPoint(x: 0, y: H - c), radius: c)
        p.addCurve(to: CGPoint(x: waist, y: h), control1: CGPoint(x: 0, y: H - c - (h - c) * 0.55), control2: CGPoint(x: waist, y: h + (h - c) * 0.45))
        p.addCurve(to: CGPoint(x: 0, y: c), control1: CGPoint(x: waist, y: h - (h - c) * 0.45), control2: CGPoint(x: 0, y: c + (h - c) * 0.55))
        p.addArc(tangent1End: .zero, tangent2End: CGPoint(x: c, y: 0), radius: c)
        p.closeSubpath()
        return p.applying(vertical ? CGAffineTransform(translationX: r.minX, y: r.minY)
                                   : CGAffineTransform(a: 0, b: 1, c: 1, d: 0, tx: r.minX, ty: r.minY))
    }
}

struct LiquidMarker<Look: View>: View {
    struct Target: Equatable { var id: AnyHashable; var rect: CGRect }
    let target: Target
    var axis: Axis = .vertical
    var radius: CGFloat = 20
    @ViewBuilder let look: (LiquidSpan) -> Look

    @State private var from: CGRect?
    @State private var progress = 1.0
    @State private var start = Date.distantPast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private func span(_ to: CGRect, _ p: Double) -> LiquidSpan {
        LiquidSpan(from: from ?? to, to: to, axis: axis, radius: radius, progress: p)
    }

    var body: some View {
        look(span(target.rect, progress))
            .onChange(of: target) { old, new in
                guard old.id != new.id, !reduceMotion else { return }
                // Diklik lagi di tengah jalan: lanjut dari bentuk yang sedang terlihat.
                let here = span(old.rect, min(1, Date().timeIntervalSince(start) / LiquidSpan.duration)).current()
                var instant = Transaction()
                instant.disablesAnimations = true
                withTransaction(instant) { from = here; progress = 0 }
                start = Date()
                Task { @MainActor in withAnimation(.linear(duration: LiquidSpan.duration)) { progress = 1 } }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// Tempat pilihan yang sedang aktif, untuk `LiquidMarker` di wadahnya.
struct MarkerSpot {
    var id: AnyHashable
    var bounds: Anchor<CGRect>
    var radius: CGFloat
    /// Area gulir tempat pilihannya berada; penanda dipotong di tepinya.
    var clip: Anchor<CGRect>?
}
nonisolated struct MarkerKey: PreferenceKey {
    static var defaultValue: MarkerSpot? { nil }
    static func reduce(value: inout MarkerSpot?, nextValue: () -> MarkerSpot?) { value = nextValue() ?? value }
}
extension View {
    func markerSpot(_ id: some Hashable, _ on: Bool, radius: CGFloat) -> some View {
        anchorPreference(key: MarkerKey.self, value: .bounds) { on ? MarkerSpot(id: AnyHashable(id), bounds: $0, radius: radius) : nil }
    }
    /// Pasang di area gulir: penandanya digambar di luar area itu, jadi harus dipotong sendiri.
    func clipsMarker() -> some View {
        transformAnchorPreference(key: MarkerKey.self, value: .bounds) { $0?.clip = $1 }
    }
    func liquidMarker(_ axis: Axis, @ViewBuilder look: @escaping (LiquidSpan) -> some View) -> some View {
        backgroundPreferenceValue(MarkerKey.self) { spot in
            GeometryReader { g in
                if let spot {
                    let rect = g[spot.bounds]
                    let clip = spot.clip.map { g[$0] }
                    // Pilihan yang utuh terlihat tidak dipotong, supaya penandanya bebas mengalir
                    // keluar masuk area gulir.
                    let cut = clip.flatMap { $0.insetBy(dx: -6, dy: -6).contains(rect) ? nil : $0 }
                    LiquidMarker(target: .init(id: spot.id, rect: rect), axis: axis, radius: spot.radius, look: look)
                        .mask(alignment: .topLeading) {
                            if let cut {
                                Color.black.frame(width: cut.width, height: cut.height).offset(x: cut.minX, y: cut.minY)
                            } else {
                                Color.black.padding(-60)
                            }
                        }
                }
            }
        }
        // Penanda di dalam wadah ini bukan milik wadah di luarnya.
        .transformPreference(MarkerKey.self) { $0 = nil }
    }
    func jelly(_ pressed: Bool) -> some View { modifier(Jelly(pressed: pressed)) }
}

// MARK: - Tombol kenyal

private struct Jelly: ViewModifier {
    let pressed: Bool
    @State private var squash = 0.0
    @State private var since = Date.distantPast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .scaleEffect(x: 1 + squash * 0.035, y: 1 - squash * 0.10)
            .onChange(of: pressed) { _, down in
                guard !reduceMotion else { return }
                if down {
                    since = Date()
                    withAnimation(.easeOut(duration: 0.10)) { squash = 1 }
                } else {
                    // Klik yang sangat cepat tetap sempat gepeng sebelum membal.
                    let wait = max(0, 0.10 - Date().timeIntervalSince(since))
                    withAnimation(.spring(response: 0.36, dampingFraction: 0.38).delay(wait)) { squash = 0 }
                }
            }
    }
}
