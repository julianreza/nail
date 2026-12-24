import SwiftUI

/// Langkah satu ticket atau satu penyiapan, dengan batang kemajuan di atasnya.
///
/// Statusnya memakai `TrackerState`, bukan `StageStatus`, karena komponen ini dibuat
/// sebelum mesin pekerjaan ada; Task 4 memetakan status mesin ke sini.
struct ProgressTracker: View {
    let title: String
    let steps: [TrackerStep]
    /// Jumlah langkah yang selesai; dihitung kalau tidak diisi.
    var done: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(title).font(.nail(14, .bold))
                Spacer(minLength: 12)
                Text("\(doneCount) dari \(steps.count)").font(.nail(13)).foregroundStyle(Theme.secondary)
            }
            bar
                .padding(.top, 14)
                .padding(.bottom, 8)
            ForEach(steps) { step in
                HStack(spacing: 12) {
                    mark(step.state)
                    Text(step.label)
                        .font(.nail(14, step.state == .running ? .semibold : .medium))
                        .foregroundStyle(step.state == .notStarted ? Theme.secondary : Theme.text)
                    Spacer(minLength: 0)
                }
                .frame(minHeight: 40)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .surface(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }

    private var bar: some View {
        Color.clear
            .frame(maxWidth: .infinity, minHeight: 16, maxHeight: 16)
            .surface(Capsule(), .sunken, amount: 0.7)
            .overlay(alignment: .leading) {
                GeometryReader { geometry in
                    Capsule()
                        .fill(Theme.coral)
                        .frame(width: max(0, geometry.size.width * fraction))
                }
                .padding(4)
            }
    }

    private var doneCount: Int {
        done ?? steps.filter(\.state.isDone).count
    }

    private var fraction: Double {
        guard !steps.isEmpty else { return 0 }
        return Double(doneCount) / Double(steps.count)
    }

    @ViewBuilder
    private func mark(_ state: TrackerState) -> some View {
        switch state {
        case .done, .skipped:
            ZStack {
                Circle().fill(Theme.coral).frame(width: 26, height: 26)
                Image(systemName: state == .done ? "checkmark" : "forward")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Theme.onCoral)
            }
        case .running:
            ZStack {
                Circle().fill(Theme.knob).frame(width: 26, height: 26)
                Circle().fill(Theme.coral).frame(width: 8, height: 8)
            }
        case .waiting, .failed:
            ZStack {
                Circle().fill(Theme.base).frame(width: 26, height: 26)
                Image(systemName: state == .failed ? "exclamationmark" : "bell.fill")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(state == .failed ? Theme.danger : Theme.coralText)
            }
            .surface(Circle(), .sunken, amount: 0.6)
        case .notStarted:
            Well(shape: Circle(), width: 26, amount: 0.6)
        }
    }
}
