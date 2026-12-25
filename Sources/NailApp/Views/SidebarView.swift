import SwiftUI

/// Bagian kiri jendela: satu kapsul timbul berisi menu. Terbuka dengan nama menunya, atau
/// ditutup sampai tinggal ikon.
struct SidebarView: View {
    let model: AppModel
    @Binding var isExpanded: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        SidebarFrame(model: model, openness: isExpanded ? 1 : 0) {
            isExpanded.toggle()
        }
        .animation(Theme.ease(reduceMotion), value: isExpanded)
    }
}

/// Lebarnya dihitung ulang di setiap gambar selama membuka dan menutup, supaya penanda
/// pilihan, yang mengikuti ukuran barisnya, melebar bersama kapsulnya.
private struct SidebarFrame: View, @MainActor Animatable {
    let model: AppModel
    /// 0 tinggal ikon, 1 terbuka penuh.
    var openness: Double
    let toggle: () -> Void

    var animatableData: Double {
        get { openness }
        set { openness = newValue }
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let width = Liquid.mix(56, 208, openness)
        MenuStrip(model: model, openness: openness, width: width, toggle: toggle)
            // Kapsulnya sendiri yang berlekuk di menu terpilih, jadi body masuk sampai ke menunya.
            .liquidMarker(.vertical) { Surface(shape: OpenCapsule(span: $0)) }
            .background {
                if model.selection == nil { Surface(shape: RoundedRectangle(cornerRadius: OpenCapsule.corner)) }
            }
            .meltCard(OpenCapsule.corner)
            .padding(.leading, 14)
            .padding(.trailing, 18)
            // Tepat di bawah tombol tutup, kecilkan, dan besarkan jendela.
            .padding(.top, 36)
            .padding(.bottom, 24)
            .animation(Theme.hover(reduceMotion), value: model.selection)
            .frame(maxHeight: .infinity, alignment: .top)
            // Nama menu yang muncul di kanan ikon tidak boleh tertutup layarnya.
            .zIndex(1)
    }
}

/// Kapsul menu dan daftar pekerjaan dengan lekukan cair di pilihan yang terbuka ke kanan, sehingga
/// pilihannya tampak satu permukaan dengan body.
///
/// Saat pindah menu, cairannya surut menjadi satu gelombang yang tertarik ke menu baru, lalu
/// mengisi lagi dan membal sedikit.
nonisolated struct OpenCapsule: Shape {
    static let corner: CGFloat = 28
    /// Tinggi dan panjang lengkung mulut lekukan di tepi kanan kapsul.
    static let lip = CGSize(width: 46, height: 24)

    var span: LiquidSpan
    var animatableData: Double { get { span.animatableData } set { span.animatableData = newValue } }

    /// 1 saat paling surut, 0 saat diam, dan sedikit di bawah 0 saat membal.
    private var ebb: Double {
        guard span.progress < 1 else { return 0 }
        let t = span.progress * LiquidSpan.duration
        return Liquid.smooth(0, 0.14, t) * (1 - Liquid.spring(t - 0.14, response: 0.42, damping: 0.45))
    }

    func path(in rect: CGRect) -> Path {
        let slot = span.current(), big = Self.corner, ebb = ebb
        let left = rect.minX, right = rect.maxX, top = rect.minY, bottom = rect.maxY
        // Membalnya paling jauh beberapa poin, supaya tidak menembus tepi kiri kapsul.
        let deep = slot.minX + (ebb > 0 ? (right - slot.minX) * 0.45 * ebb : 14 * ebb)
        // Ujung kirinya setengah elips: setengah lingkaran saat diam, punggung gelombang saat tertarik.
        let depth = right - deep, tall = slot.height / 2
        let cap = min(tall, depth * 0.6), mouth = min(Self.lip.width * (1 + max(0, ebb)), depth - cap)
        // Dekat ujung kapsul, sudut dan mulut lekukannya berbagi ruang yang tersisa.
        let lip = Self.lip.height * (1 + 1.4 * max(0, ebb))
        let above = max(0, slot.minY - top), below = max(0, bottom - slot.maxY)
        let upperLip = min(lip, above * 0.55), lowerLip = min(lip, below * 0.55)
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

        var p = Path()
        p.move(to: point(left + big, top))
        p.addArc(tangent1End: point(right, top), tangent2End: point(right, bottom), radius: min(big, above - upperLip))
        p.addLine(to: point(right, slot.minY - upperLip))
        p.addCurve(to: point(right - mouth, slot.minY), control1: point(right, slot.minY - upperLip * 0.25),
                   control2: point(right - mouth * 0.35, slot.minY))
        p.addLine(to: point(deep + cap, slot.minY))
        // 0,55 adalah panjang gagang yang membuat lengkung Bezier mengikuti elips.
        p.addCurve(to: point(deep, slot.midY), control1: point(deep + cap * 0.45, slot.minY), control2: point(deep, slot.midY - tall * 0.55))
        p.addCurve(to: point(deep + cap, slot.maxY), control1: point(deep, slot.midY + tall * 0.55), control2: point(deep + cap * 0.45, slot.maxY))
        p.addLine(to: point(right - mouth, slot.maxY))
        p.addCurve(to: point(right, slot.maxY + lowerLip), control1: point(right - mouth * 0.35, slot.maxY),
                   control2: point(right, slot.maxY + lowerLip * 0.25))
        p.addArc(tangent1End: point(right, bottom), tangent2End: point(left, bottom), radius: min(big, below - lowerLip))
        p.addArc(tangent1End: point(left, bottom), tangent2End: point(left, top), radius: big)
        p.addArc(tangent1End: point(left, top), tangent2End: point(right, top), radius: big)
        p.closeSubpath()
        return p
    }
}
