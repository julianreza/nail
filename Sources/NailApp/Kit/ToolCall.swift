import SwiftUI

/// Satu alat yang dipakai agent, dengan hasilnya di balik satu klik.
struct ToolCallCard: View {
    enum State { case running, done, failed }

    let name: String
    let summary: String
    var state: State = .done
    /// Waktu atau jumlah baris, mis. "2,4 dtk".
    var note: String?
    var output: String?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    // Qualified: the nested `State` enum would otherwise shadow SwiftUI's property wrapper
    // on toolchains that resolve the member type first (the CI runner does).
    @SwiftUI.State private var open = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(Theme.ease(reduceMotion)) { open.toggle() }
            } label: {
                HStack(spacing: 12) {
                    mark
                    VStack(alignment: .leading, spacing: 2) {
                        Text(name).font(.nail(14, .semibold))
                        Text(summary).font(.nail(13)).foregroundStyle(Theme.secondary)
                    }
                    Spacer(minLength: 12)
                    if let note {
                        Text(note).font(.nail(12)).foregroundStyle(state == .failed ? Theme.coralText : Theme.secondary)
                    }
                    if output != nil {
                        Image(systemName: "chevron.down")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Theme.secondary)
                            .rotationEffect(.degrees(open ? 180 : 0))
                    }
                }
                .padding(.horizontal, 14)
                .frame(minHeight: 54, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if open, let output {
                VStack(alignment: .leading, spacing: 12) {
                    Text(output)
                        .font(.nailMono(12))
                        .foregroundStyle(Theme.text)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                        .padding(.horizontal, 4)
                        .surface(RoundedRectangle(cornerRadius: 16, style: .continuous), .flat, fill: Theme.reading)
                    if state == .failed {
                        KitButton("Coba lagi", symbol: "arrow.clockwise", compact: true) {}
                    }
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 14)
            }
        }
        .surface(RoundedRectangle(cornerRadius: 20, style: .continuous), .flat, fill: .clear)
    }

    private var mark: some View {
        Group {
            switch state {
            case .running:
                Spinner(size: 16)
            case .done:
                Image(systemName: "checkmark")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Theme.success)
            case .failed:
                Image(systemName: "exclamationmark")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Theme.coralText)
            }
        }
        .frame(width: 20)
    }
}

/// Beberapa pemanggilan alat yang dikelompokkan, mis. "Memakai 3 alat · 2,4 dtk".
struct ToolCallGroup<Content: View>: View {
    var label: String
    @ViewBuilder var content: Content

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var open = true

    init(label: String, @ViewBuilder content: () -> Content) {
        self.label = label
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(Theme.ease(reduceMotion)) { open.toggle() }
            } label: {
                HStack(spacing: 12) {
                    Text(label).font(.nail(14, .medium)).foregroundStyle(Theme.secondary)
                    Spacer(minLength: 8)
                    Text(open ? "Tampilkan lebih sedikit" : "Tampilkan semua")
                        .font(.nail(13, .semibold))
                        .foregroundStyle(Theme.coralText)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Theme.secondary)
                        .rotationEffect(.degrees(open ? 180 : 0))
                }
                .padding(.horizontal, 14)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if open {
                VStack(alignment: .leading, spacing: 4) { content }
                    .padding(.horizontal, 4)
                    .padding(.bottom, 8)
            }
        }
        .padding(10)
        .surface(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
    }
}
