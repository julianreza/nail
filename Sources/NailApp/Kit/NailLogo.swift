import SwiftUI

/// Logo di dalam app: huruf timbul dengan tetes coral, tanpa kotak.
///
/// Hurufnya berlawanan dengan latarnya, terang di mode gelap dan gelap di mode terang, supaya
/// N terbaca sekecil ini.
struct NailLogo: View {
    var size: CGFloat = 36

    var body: some View {
        let scale = size / 100
        Letter()
            .fill(Theme.text
                .shadow(.inner(color: .white.opacity(0.35), radius: 0.8, x: 0.8, y: 0.8))
                .shadow(.inner(color: .black.opacity(0.3), radius: 1, x: -0.9, y: -0.9)))
            // Tepi rapat di sisi terang dan sisi gelap; bayangan lebarnya dari `Surface`.
            .shadow(color: Theme.light, radius: 0.5, x: -0.8, y: Capture.flip(-0.8))
            .shadow(color: Theme.shade, radius: 1, x: 1, y: Capture.flip(1))
            .background { Surface(shape: Letter(), depth: .small(1.3)) }
            .overlay {
                Circle()
                    .fill(Theme.coral)
                    .frame(width: NailMark.dropSize * scale, height: NailMark.dropSize * scale)
                    .position(x: NailMark.drop.x * scale, y: NailMark.drop.y * scale)
            }
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }

    private nonisolated struct Letter: Shape {
        func path(in rect: CGRect) -> Path {
            NailMark.letter.applying(CGAffineTransform(scaleX: rect.width / 100, y: rect.height / 100))
        }
    }
}
