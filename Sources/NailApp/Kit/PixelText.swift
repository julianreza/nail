import NailCore
import SwiftUI

/// Teks dari titik-titik, dengan garis dasar dan tinggi baris dari `font` supaya sekitarnya tidak bergeser.
struct PixelText: View {
    let text: String
    let layout: PixelLayout
    let dot: CGFloat
    let font: Font

    @Environment(\.displayScale) private var displayScale

    init(_ text: String, layout: PixelLayout, dot: CGFloat, font: Font) {
        self.text = text
        self.layout = layout
        self.dot = dot
        self.font = font
    }

    var body: some View {
        // Dibulatkan ke piksel layar, supaya titiknya tajam juga di layar yang bukan Retina.
        let pixel = 1 / displayScale
        let step = max(2 * pixel, (dot * displayScale).rounded() * pixel)
        // Di huruf kecil celahnya memakan sepertiga titik dan tulisannya memudar, jadi dirapatkan.
        let side = dot < 2.5 ? step : step - pixel
        ZStack(alignment: .leadingFirstTextBaseline) {
            Text("A").font(font).hidden()
            Canvas { context, _ in
                var path = Path()
                for dot in layout.dots {
                    path.addRect(CGRect(x: CGFloat(dot.column) * step, y: CGFloat(dot.row) * step,
                                        width: side, height: side))
                }
                context.fill(path, with: .foreground)
            }
            .frame(width: CGFloat(layout.columns) * step, height: CGFloat(PixelFont.rows) * step)
            .alignmentGuide(.firstTextBaseline) { _ in CGFloat(PixelFont.baseline) * step }
        }
        .accessibilityRepresentation { Text(text) }
    }
}

/// Teks piksel kalau pendek dan muat satu baris, selain itu font biasa.
struct PixelTitle: View {
    enum Style {
        case page, card, number, duration
        /// Tulisan tetes: ukurannya mengikuti tetesnya.
        case drop(size: CGFloat)

        /// Dari yang terbesar; dipakai yang pertama muat.
        var dots: [CGFloat] {
            switch self {
            case .page: [3, 2.5]
            case .number: [3.5]
            case .card: [2.5, 2]
            case .duration: [2.5]
            case .drop(let size): [2.5, 2, 1.5].filter { $0 <= max(1.5, size * 0.105) }
            }
        }
        var size: CGFloat {
            switch self {
            case .page: 28
            case .card: 16
            case .number: 34
            case .duration: 24
            case .drop(let size): size
            }
        }
        var tracking: CGFloat { switch self { case .page: -0.03; case .number: -0.6; default: 0 } }
        var lines: Int { if case .drop = self { 1 } else { 2 } }
    }

    let text: String
    let style: Style
    private let lines: Int

    init(_ text: String, _ style: Style, lines: Int? = nil) {
        self.text = text
        self.style = style
        self.lines = lines ?? style.lines
    }

    private var font: Font { .system(size: style.size, weight: .bold) }

    var body: some View {
        if let layout = PixelFont.title(text) {
            ViewThatFits(in: .horizontal) {
                ForEach(style.dots, id: \.self) { PixelText(text, layout: layout, dot: $0, font: font) }
                regular
            }
        } else {
            regular
        }
    }

    private var regular: some View {
        Text(text).font(font).tracking(style.tracking).lineLimit(lines)
    }
}
