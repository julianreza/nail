import SwiftUI

/// Bagian gambar yang dipakai pohon keputusan dan peta ide.

extension View {
    /// Kartu di atas latar cair. Bayangan terang milik `surface` menjadi pendar putih di atas warna, jadi tidak dipakai.
    func floating(_ shape: some Shape, fill: Color = Theme.base) -> some View {
        background { shape.fill(fill).shadow(color: .black.opacity(0.18), radius: 9, y: Capture.flip(5)) }
    }
}

struct FloatingPress<S: Shape>: ButtonStyle {
    let shape: S
    var fill = Theme.base

    func makeBody(configuration: Configuration) -> some View {
        configuration.label.floating(shape, fill: fill).jelly(configuration.isPressed)
    }
}

struct NumberBadge: View {
    let number: Int
    let isPicked: Bool

    var body: some View {
        Text("\(number)")
            .font(.nail(12, .bold))
            .foregroundStyle(isPicked ? Theme.onCoral : Theme.secondary)
            .frame(width: 24, height: 24)
            .background(isPicked ? Theme.coral : Theme.skeleton, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .accessibilityHidden(true)
    }
}

// MARK: - Garis

/// Satu garis cabang: putus-putus, atau tebal dan mengalir dari pangkalnya.
struct Branch: View {
    /// Jarak batang pohon tegak dari sisi kiri kartu asalnya.
    static let inset: CGFloat = 22
    nonisolated static let bend: CGFloat = 18

    let start: CGPoint
    let end: CGPoint
    let isUpright: Bool
    let isOn: Bool
    /// Garis putus-putus biasanya langsung ada; di peta ide ikut mengalir.
    var dashesFlow = false
    var delay = 0.0

    @State private var flow = 0.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Curve(start: start, end: end, isUpright: isUpright)
            .trim(from: 0, to: Capture.isOffscreen || reduceMotion || !(isOn || dashesFlow) ? 1 : flow)
            .stroke(Theme.coralText.opacity(isOn ? 1 : 0.65),
                    style: isOn ? StrokeStyle(lineWidth: 4, lineCap: .round) : StrokeStyle(lineWidth: 2, lineCap: .round, dash: [0.5, 6]))
            .id(isOn)
            .onChange(of: isOn, initial: true) {
                flow = 0
                withAnimation(Theme.ease(reduceMotion)?.delay(delay)) { flow = 1 }
            }
    }
}

private nonisolated struct Curve: Shape {
    var start: CGPoint
    var end: CGPoint
    let isUpright: Bool

    var animatableData: AnimatablePair<CGPoint.AnimatableData, CGPoint.AnimatableData> {
        get { AnimatablePair(start.animatableData, end.animatableData) }
        set { start.animatableData = newValue.first; end.animatableData = newValue.second }
    }

    func path(in _: CGRect) -> Path {
        Path { path in
            path.move(to: start)
            if isUpright {
                path.addLine(to: CGPoint(x: start.x, y: max(start.y, end.y - Branch.bend)))
                path.addQuadCurve(to: end, control: CGPoint(x: start.x, y: end.y))
            } else {
                let middle = (start.x + end.x) / 2
                path.addCurve(to: end, control1: CGPoint(x: middle, y: start.y), control2: CGPoint(x: middle, y: end.y))
            }
        }
    }
}

// MARK: - Status dan balasan

struct StatusPill: View {
    let status: AgentStatus

    var body: some View {
        HStack(spacing: 10) {
            if status.isWorking {
                Spinner(size: 14, color: Theme.coral)
            } else {
                Circle().fill(Theme.coral).frame(width: 8, height: 8)
            }
            Text(status.text).lineLimit(1).truncationMode(.middle)
            if let since = status.since {
                TimelineView(.periodic(from: since, by: 1)) { context in
                    Text(Self.duration(context.date.timeIntervalSince(since)))
                        .monospacedDigit()
                        .foregroundStyle(Theme.onPill.opacity(0.75))
                }
                .fixedSize()
                .accessibilityHidden(true)
            }
        }
        .font(.nail(13, .semibold))
        .foregroundStyle(Theme.onPill)
        .padding(.horizontal, 16)
        .frame(minHeight: 40)
        .floating(Capsule(), fill: Theme.pill)
        .accessibilityElement(children: .combine)
    }

    static func duration(_ seconds: TimeInterval) -> String {
        let whole = max(0, Int(seconds))
        return whole < 60 ? "\(whole) dtk" : "\(whole / 60) mnt \(whole % 60) dtk"
    }
}

/// Teks yang dibatasi barisnya, dan memberi tahu kalau ada yang terpotong.
struct ClampedText: View {
    let text: Text
    /// `nil` menampilkan semuanya.
    let lines: Int?
    @Binding var isCut: Bool

    @State private var shown: CGFloat = 0
    @State private var whole: CGFloat = 0

    var body: some View {
        text
            .lineLimit(lines)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { shown = $0; update() }
            .background(alignment: .top) {
                text
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { whole = $0; update() }
                    .hidden()
            }
    }

    private func update() {
        if lines != nil { isCut = whole > shown + 2 }
    }
}

/// Balasan agent, tiga baris sampai pemilik membukanya.
struct ReplyCard: View {
    let text: String

    @State private var isOpen = false
    @State private var isCut = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if isOpen {
                MarkdownText(text)
            } else {
                ClampedText(text: Text(MarkdownText.preview(text)).font(.nail(14)), lines: 3, isCut: $isCut).textSelection(.enabled)
            }
            if isOpen || isCut {
                Button(isOpen ? "Ringkas" : "Selengkapnya") {
                    withAnimation(Theme.ease(reduceMotion)) { isOpen.toggle() }
                }
                .buttonStyle(.plain)
                .font(.nail(13, .semibold))
                .foregroundStyle(Theme.coralText)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 11)
        .frame(maxWidth: 720, alignment: .leading)
        .floating(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Balasan agent")
    }
}
