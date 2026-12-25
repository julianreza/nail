import NailCore
import SwiftUI

/// "Butuh Anda": every owner decision from every project in one place, built from
/// `attention(in:)`. Each row opens the exact job or ticket it came from.
struct AttentionView: View {
    let model: AppModel

    private var items: [Attention] { model.attention }
    /// Bertambah setiap ada keputusan baru, supaya Tetes melambai lagi.
    @State private var calls = 0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                header
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .top, spacing: 28) {
                        inbox
                        summaryCard.frame(width: 300)
                    }
                    VStack(alignment: .leading, spacing: 22) {
                        inbox
                        summaryCard
                    }
                }
            }
            .padding(.top, 24)
            .padding(.leading, 20)
            .padding(.trailing, 32)
            .padding(.bottom, 32)
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onChange(of: items.map(\.id)) { old, new in
            if !Set(new).subtracting(old).isEmpty { calls += 1 }
        }
    }

    private var inbox: some View {
        AttentionInbox(
            title: "Butuh Anda",
            items: items,
            runners: model.runners,
            onOpen: { item in model.open(item) }
        )
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    private var header: some View {
        HStack(spacing: 16) {
            if !items.isEmpty { Tetes(.waiting, size: 72, pulse: calls) }
            VStack(alignment: .leading, spacing: 2) {
                Text("Butuh Anda")
                    .font(.system(size: 28, weight: .bold))
                    .tracking(-0.03)
                Text("Semua keputusan dari semua project, di satu tempat")
                    .font(.nail(14))
                    .foregroundStyle(Theme.secondary)
            }
        }
    }

    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Ringkasan").font(.nail(16, .bold))
            summaryRow("Menunggu Anda", items.count)
            summaryRow("Ticket", model.openTickets)
            summaryRow("Tahap", items.filter { $0.ticketID == nil }.count)
            summaryRow("Siap digabung", items.filter { $0.title == "Siap digabung" }.count)
            KitSeparator()
            Text("Pintasan")
                .font(.nail(13, .semibold))
                .foregroundStyle(Theme.secondary)
            HStack(spacing: 8) {
                Kbd("Tab")
                Text("pindah tombol").font(.nail(13)).foregroundStyle(Theme.secondary)
            }
            HStack(spacing: 8) {
                Kbd("\u{21A9}")
                Text("buka yang dipilih").font(.nail(13)).foregroundStyle(Theme.secondary)
            }
        }
        .kitCard(padding: 22, radius: Theme.sectionRadius)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Ringkasan Butuh Anda")
    }

    private func summaryRow(_ label: String, _ value: Int) -> some View {
        HStack(spacing: 12) {
            Text(label).font(.nail(14))
            Spacer(minLength: 12)
            Text("\(value)").font(.nail(14, .bold))
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(label): \(value)")
    }
}

/// The design's decision card: a count, one row per item, and an empty state.
private struct AttentionInbox: View {
    let title: String
    let items: [Attention]
    let runners: [JobRunner]
    let onOpen: (Attention) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                Text(title).font(.nail(16, .bold))
                if !items.isEmpty {
                    Text("\(items.count)")
                        .font(.nail(13, .bold))
                        .foregroundStyle(Theme.onCoral)
                        .frame(minWidth: 26, minHeight: 26)
                        .surface(Capsule(), .flat, fill: Theme.coral)
                }
                Spacer(minLength: 0)
            }
            .padding(.bottom, items.isEmpty ? 0 : 6)

            if items.isEmpty {
                EmptyState(
                    title: "Tidak ada yang menunggu",
                    detail: "Agent terus bekerja. Anda diberi tahu kalau ada keputusan baru.",
                    mascot: Tetes(.done, size: 112)
                )
                .padding(.top, 6)
            } else {
                ForEach(items) { item in
                    row(item)
                }
            }
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .surface(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
        .meltCard(Theme.cardRadius)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(title), \(items.count) menunggu")
    }

    private func row(_ item: Attention) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: 12) {
                text(item)
                Spacer(minLength: 12)
                openButton(item)
            }
            VStack(alignment: .leading, spacing: 12) {
                text(item)
                openButton(item)
            }
        }
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func text(_ item: Attention) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(item.title).font(.nail(14, .semibold))
            Text(detail(item))
                .font(.nail(13))
                .foregroundStyle(Theme.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func openButton(_ item: Attention) -> some View {
        KitButton("Buka", compact: true) { onOpen(item) }
            .help(item.ticketID == nil ? "Buka pekerjaan" : "Buka ticket \(item.ticketID ?? "")")
            .accessibilityLabel("Buka \(item.title)")
    }

    /// Adds the owning job or ticket so the list is usable across projects.
    private func detail(_ item: Attention) -> String {
        guard let runner = runners.first(where: { $0.id == item.jobID }) else { return item.detail }
        let owner = item.ticketID.map { "\($0) · \(runner.job.title)" } ?? runner.job.title
        return "\(owner) — \(item.detail)"
    }
}
