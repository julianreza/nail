import AppKit
import NailCore
import SwiftUI

/// Isi menu bar: yang menunggu pemilik, lalu yang sedang dikerjakan agent.
/// Menekan satu baris membuka layarnya di jendela utama.
struct MenuBarView: View {
    let model: AppModel
    /// Membuka jendela utama; diisi scene, dan kosong di foto layar.
    var openMain: () -> Void = {}

    private static let limit = 5

    var body: some View {
        let waiting = model.attention
        let running = model.liveRuns
        VStack(alignment: .leading, spacing: 14) {
            if waiting.isEmpty, running.isEmpty {
                Text("Tidak ada yang berjalan.").font(.nail(14, .semibold))
                Text("Agent diam dan tidak ada yang menunggu Anda.")
                    .font(.nail(13)).foregroundStyle(Theme.secondary)
            }
            if !waiting.isEmpty {
                section("Butuh Anda", count: waiting.count) {
                    ForEach(waiting.prefix(Self.limit)) { item in
                        row(symbol: "bell.fill", tint: Theme.coralText, title: item.title,
                            detail: "\(model.jobTitle(item.jobID)) · \(item.detail)") {
                            model.open(item)
                        }
                    }
                }
                if waiting.count > Self.limit {
                    KitButton("Lihat semua \(waiting.count)", role: .ghost, compact: true) { go { model.showAttention() } }
                }
            }
            if !running.isEmpty {
                section("Sedang jalan", count: nil) {
                    ForEach(running.prefix(Self.limit)) { run in
                        row(symbol: run.agent.symbol, tint: Theme.text, title: run.title,
                            detail: "\(run.agent.name) · \(run.detail)", since: run.since) {
                            model.select(run.target)
                        }
                    }
                }
            }
            KitSeparator()
            HStack(spacing: 12) {
                KitButton("Buka Nail", compact: true) { go {} }
                KitButton("Pekerjaan baru", role: .ghost, symbol: "plus", compact: true) { go { model.beginNewJob() } }
            }
        }
        .padding(18)
        .frame(width: 340, alignment: .leading)
        .background(Theme.base)
        .foregroundStyle(Theme.text)
    }

    private func go(_ action: () -> Void) {
        action()
        openMain()
    }

    private func section(_ title: String, count: Int?, @ViewBuilder rows: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 10) {
                Text(title).font(.nail(13, .semibold)).foregroundStyle(Theme.secondary)
                if let count { CountBadge(count: count) }
            }
            rows()
        }
    }

    private func row(symbol: String, tint: Color, title: String, detail: String, since: Date? = nil,
                     action: @escaping () -> Void) -> some View {
        Button { go(action) } label: {
            HStack(spacing: 12) {
                Image(systemName: symbol).font(.system(size: 13, weight: .semibold)).foregroundStyle(tint).frame(width: 20)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.nail(14, .semibold)).lineLimit(1)
                    Text(detail).font(.nail(12)).foregroundStyle(Theme.secondary).lineLimit(1)
                }
                Spacer(minLength: 8)
                if let since {
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        Text(Clock.duration(context.date.timeIntervalSince(since)))
                            .font(.nail(12).monospacedDigit()).foregroundStyle(Theme.secondary)
                    }
                }
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint("Membuka di jendela Nail")
    }
}
