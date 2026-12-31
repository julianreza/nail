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
        ZStack(alignment: .leadingFirstTextBaseline) {
            Text("A").font(font).hidden()
            Canvas { context, _ in
                var path = Path()
                for dot in layout.dots {
                    path.addRect(CGRect(x: CGFloat(dot.column) * step, y: CGFloat(dot.row) * step,
                                        width: step - pixel, height: step - pixel))
                }
                context.fill(path, with: .color(Theme.text))
            }
            .frame(width: CGFloat(layout.columns) * step, height: CGFloat(PixelFont.rows) * step)
            .alignmentGuide(.firstTextBaseline) { _ in CGFloat(PixelFont.baseline) * step }
        }
        .accessibilityRepresentation { Text(text) }
    }
}

/// Nama pekerjaan: piksel kalau pendek dan muat satu baris, selain itu font biasa.
struct JobTitle: View {
    let title: String

    private static let font = Font.system(size: 28, weight: .bold)

    init(_ title: String) { self.title = title }

    var body: some View {
        if let layout = PixelFont.title(title) {
            ViewThatFits(in: .horizontal) {
                PixelText(title, layout: layout, dot: 3, font: Self.font)
                regular
            }
        } else {
            regular
        }
    }

    private var regular: some View {
        Text(title).font(Self.font).tracking(-0.03).lineLimit(2)
    }
}

struct IdeaBoardTitle: View {
    private static let title = "Papan ide"
    private static let layout = PixelFont.layout(title)

    var body: some View {
        if let layout = Self.layout {
            PixelText(Self.title, layout: layout, dot: 2.5, font: .nail(16, .bold))
        }
    }
}
