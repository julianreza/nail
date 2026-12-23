import SwiftUI

/// Kilau yang bergerak dari kiri ke kanan; inti dari Skeleton dan efek Shimmer.
/// Reduce Motion mematikannya, jadi yang tersisa hanya satu warna diam.
struct ShimmerBand: View {
    var glint: Color = Theme.skeletonGlint
    var duration: Double = 1.5

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var travel: CGFloat = -1

    var body: some View {
        GeometryReader { geometry in
            let width = max(geometry.size.width, 1)
            LinearGradient(colors: [.clear, glint, .clear], startPoint: .leading, endPoint: .trailing)
                .frame(width: width)
                .offset(x: reduceMotion ? 0 : travel * width * 1.6)
                .opacity(reduceMotion ? 0.35 : 1)
                .onAppear(perform: start)
        }
    }

    private func start() {
        guard !reduceMotion else { return }
        withAnimation(.linear(duration: duration).repeatForever(autoreverses: false)) { travel = 1 }
    }
}

/// Teks yang berkilau selama agent menulis; dipakai ThinkingLoader dan Shimmer.
struct ShimmerText: View {
    let text: String
    var size: CGFloat = 14
    var weight: Font.Weight = .medium
    var base: Color = Theme.secondary
    var glint: Color = Theme.skeletonText

    init(_ text: String, size: CGFloat = 14, weight: Font.Weight = .medium,
         base: Color = Theme.secondary, glint: Color = Theme.skeletonText) {
        self.text = text
        self.size = size
        self.weight = weight
        self.base = base
        self.glint = glint
    }

    var body: some View {
        label
            .foregroundStyle(base)
            .overlay {
                ShimmerBand(glint: glint)
                    .mask(label.foregroundStyle(.black))
                    .allowsHitTesting(false)
            }
    }

    private var label: some View {
        Text(text).font(.nail(size, weight))
    }
}

/// Blok abu-abu yang berkilau, dipakai saat isi belum ada.
struct KitSkeleton: View {
    var width: CGFloat?
    var height: CGFloat = 12
    var radius: CGFloat = 6

    var body: some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
            .fill(Theme.skeleton)
            .frame(width: width, height: height)
            .overlay {
                ShimmerBand()
                    .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            }
            .accessibilityLabel("Memuat")
    }
}

/// Efek "Shimmer": satu baris teks dan satu batang yang berkilau.
struct KitShimmerLoader: View {
    var text = "Menyusun ticket dari spec"

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ShimmerText(text, size: 16, weight: .bold)
            KitSkeleton(width: 220, height: 40, radius: 20)
        }
    }
}
