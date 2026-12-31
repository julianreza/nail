import NailCore
import SwiftUI

/// Log satu ticket yang dibaca seperti cerita: satu kelompok per tahap yang dijalankan,
/// dengan waktu, hasil, dan pertanyaan agent di tempat terjadinya.
struct ActivityLog: View {
    let job: Job
    let records: [RunRecord]
    let entries: [ActivityEntry]
    let openWaits: [UUID: Date]
    var title = "Aktivitas"

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Kelompok yang dibuka atau ditutup sendiri oleh pemilik.
    @State private var toggled: [UUID: Bool] = [:]

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text(title).font(.nail(16, .bold))
                Spacer(minLength: 8)
                Text("\(records.count) kali jalan").font(.nail(13)).foregroundStyle(Theme.secondary)
            }
            // Lama yang masih berjalan ikut bertambah.
            TimelineView(.periodic(from: .now, by: 1)) { context in
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(records) { record in
                        run(record, now: context.date)
                    }
                }
            }
        }
        .kitCard(padding: 22, radius: Theme.sectionRadius)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(title), \(records.count) kali jalan")
    }

    /// Dua jalan terakhir terbuka; yang lama cukup judulnya.
    private func isOpen(_ record: RunRecord) -> Bool {
        toggled[record.id] ?? records.suffix(2).contains { $0.id == record.id }
    }

    private func run(_ record: RunRecord, now: Date) -> some View {
        let lines = entries.filter { $0.runID == record.id }
        let open = isOpen(record)
        let last = record.id == records.last?.id
        return HStack(alignment: .top, spacing: 14) {
            VStack(spacing: 6) {
                mark(record)
                if !last {
                    Capsule().fill(Theme.grid).frame(width: 2).frame(maxHeight: .infinity)
                }
            }
            .frame(width: 28)
            VStack(alignment: .leading, spacing: 8) {
                Button {
                    withAnimation(Theme.ease(reduceMotion)) { toggled[record.id] = !open }
                } label: {
                    HStack(spacing: 10) {
                        Text(record.stageName).font(.nail(14, .bold))
                        Text(result(record)).font(.nail(13)).foregroundStyle(resultColor(record))
                        Spacer(minLength: 8)
                        Text("\(Clock.time(record.start)) · \(Clock.duration((record.end ?? now).timeIntervalSince(record.start)))")
                            .font(.nail(12).monospacedDigit())
                            .foregroundStyle(Theme.secondary)
                        Image(systemName: "chevron.down")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Theme.secondary)
                            .rotationEffect(.degrees(open ? 180 : 0))
                            .opacity(lines.isEmpty ? 0 : 1)
                    }
                    .frame(minHeight: 28)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(lines.isEmpty)
                .accessibilityValue(open ? "terbuka" : "tertutup")
                if open {
                    ForEach(lines) { line($0, record: record, now: now) }
                }
            }
            .padding(.bottom, last ? 0 : 20)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private func line(_ entry: ActivityEntry, record: RunRecord, now: Date) -> some View {
        if entry.isQuestion {
            let waited = openWaits[record.id].map { now.timeIntervalSince($0) }
            VStack(alignment: .leading, spacing: 6) {
                Text(waited.map { "Menunggu izin Anda, \(Clock.duration($0))" } ?? "Izin sudah dijawab")
                    .font(.nail(13, .semibold))
                    .foregroundStyle(waited == nil ? Theme.secondary : Theme.coralText)
                Text(entry.text)
                    .font(.nailMono(12))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .surface(RoundedRectangle(cornerRadius: 12, style: .continuous), .flat, fill: Theme.reading)
            }
        } else {
            Text(entry.text)
                .font(.nail(13))
                .foregroundStyle(Theme.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private func mark(_ record: RunRecord) -> some View {
        if record.end == nil, openWaits[record.id] == nil {
            Spinner(size: 16).frame(width: 28, height: 28)
        } else {
            let (symbol, color): (String, Color) = switch record.outcome {
            case .succeeded: ("checkmark", Theme.success)
            case .checkFailed: ("arrow.uturn.backward", Theme.danger)
            case .failed: ("exclamationmark", Theme.danger)
            case .cancelled: ("stop.fill", Theme.secondary)
            case nil: ("bell.fill", Theme.coralText)
            }
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(color)
                .frame(width: 28, height: 28)
                .surface(Circle(), .sunken, amount: 0.6)
                .accessibilityHidden(true)
        }
    }

    private func result(_ record: RunRecord) -> String {
        switch record.outcome {
        case .succeeded: "selesai"
        case .checkFailed: "perlu perbaikan"
        case .failed: "gagal"
        case .cancelled: "dihentikan"
        case nil: openWaits[record.id] == nil ? "\(job.worker(of: record)) sedang bekerja" : "menunggu Anda"
        }
    }

    private func resultColor(_ record: RunRecord) -> Color {
        switch record.outcome {
        case .succeeded, .cancelled: Theme.secondary
        case .checkFailed, .failed: Theme.danger
        case nil: openWaits[record.id] == nil ? Theme.secondary : Theme.coralText
        }
    }
}
