import NailCore
import SwiftUI

/// Peta ticket: kartu disusun menurut urutan kerja, dan isi ticket terpilih di bawahnya.
///
/// Selama rencananya menunggu persetujuan, tiap ticket bisa dikomentari; "Minta revisi" mengirim
/// semuanya sekaligus. Tombol Setujui tetap di bilah keputusan. Setelah tahapnya selesai, kartu
/// menunjukkan status terkininya dan layarnya hanya untuk dibaca.
struct TicketPlanView: View {
    let model: AppModel
    let runner: JobRunner
    let stage: Stage
    var readOnly = false

    /// Indeks, karena rencana yang salah bisa memiliki dua ticket dengan id yang sama.
    @State private var picked = 0
    @State private var width: CGFloat = 900

    private static let sideWidth: CGFloat = 290
    private static let labelWidth: CGFloat = 128
    private static let gap: CGFloat = 18

    private var job: Job { runner.job }
    private var tickets: [Ticket] { job.tickets }
    private var ticket: Ticket? { tickets.indices.contains(picked) ? tickets[picked] : tickets.first }
    private var working: Bool { !readOnly && job.stageStatus[stage.id] == .running }
    private var comments: [TicketComment] { runner.ticketComments }
    private var isWide: Bool { width >= 760 }

    var body: some View {
        let layout = isWide ? AnyLayout(HStackLayout(alignment: .top, spacing: 28))
                            : AnyLayout(VStackLayout(alignment: .leading, spacing: 22))
        VStack(alignment: .leading, spacing: 22) {
            mapCard
            layout {
                if let ticket { detailCard(ticket) }
                if !readOnly || !comments.isEmpty {
                    commentsCard.frame(width: isWide ? Self.sideWidth : nil)
                }
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }

    // MARK: - Peta

    private var mapCard: some View {
        let columns = isWide ? 3 : 2
        let steps = ticketMap(tickets, columns: columns)
        return VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 12) {
                Text("Rencana ticket").font(.nail(16, .bold))
                Spacer(minLength: 8)
                Text("\(tickets.count) ticket, \(steps.count) langkah").font(.nail(13)).foregroundStyle(Theme.secondary)
            }
            if !readOnly { check }
            VStack(alignment: .leading, spacing: isWide ? 30 : 24) {
                ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                    stepRow(index, step)
                }
            }
            .backgroundPreferenceValue(TicketSpot.self) { spots in
                if isWide {
                    GeometryReader { area in
                        TicketWires(lines: lines(spots, area))
                            .stroke(Theme.gutter, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                            .opacity(0.55)
                    }
                    .accessibilityHidden(true)
                }
            }
            .opacity(working ? 0.45 : 1)
            .overlay { if working { ThinkingLoader(phase: "Merevisi rencana") } }
        }
        .kitCard(padding: 22, radius: Theme.sectionRadius)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Peta ticket, \(tickets.count) ticket dalam \(steps.count) langkah")
    }

    /// Hasil pemeriksaan rencana, di atas petanya.
    @ViewBuilder
    private var check: some View {
        let issues = checkTicketPlan(tickets, specPoints: job.specPoints)
        if issues.isEmpty {
            HStack(spacing: 10) {
                Image(systemName: "checkmark").font(.system(size: 13, weight: .bold)).foregroundStyle(Theme.success)
                Text("Setiap poin spec sudah punya ticket, dan ketergantungannya sah.")
                    .font(.nail(13)).foregroundStyle(Theme.secondary)
            }
            .accessibilityElement(children: .combine)
        } else {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(issues, id: \.self) { issueRow($0) }
            }
        }
    }

    private func issueRow(_ issue: TicketPlanIssue) -> some View {
        let blocks = issue.blocksApproval
        return HStack(alignment: .top, spacing: 12) {
            Image(systemName: blocks ? "exclamationmark" : "info.circle")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(blocks ? Theme.danger : Theme.secondary)
                .frame(width: 20)
            Text(issue.message)
                .font(.nail(13))
                .foregroundStyle(blocks ? Theme.text : Theme.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 12)
            Badge(blocks ? "Menghalangi persetujuan" : "Peringatan", tone: blocks ? .danger : .neutral)
        }
        .padding(.vertical, 10)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(issue.message) \(blocks ? "Menghalangi persetujuan." : "Peringatan.")")
    }

    private func stepRow(_ index: Int, _ step: TicketStep) -> some View {
        let layout = isWide ? AnyLayout(HStackLayout(alignment: .top, spacing: Self.gap))
                            : AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
        return layout {
            VStack(alignment: .leading, spacing: 2) {
                Text("Langkah \(index + 1)").font(.nail(13, .bold))
                Text(caption(index, step)).font(.nail(12)).foregroundStyle(Theme.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(width: isWide ? Self.labelWidth : nil, alignment: .leading)
            .padding(.top, isWide ? 14 : 0)
            VStack(spacing: Self.gap) {
                ForEach(Array(step.rows.enumerated()), id: \.offset) { _, row in
                    HStack(alignment: .top, spacing: Self.gap) {
                        ForEach(Array(row.enumerated()), id: \.offset) { _, index in
                            if let index {
                                card(index)
                            } else {
                                Color.clear.frame(maxWidth: .infinity, maxHeight: 1)
                            }
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .accessibilityElement(children: .contain)
    }

    private func caption(_ index: Int, _ step: TicketStep) -> String {
        if step.isStuck { return "Saling menunggu" }
        if index > 0 { return "Setelah yang ditunggu digabung" }
        return step.rows.joined().compactMap { $0 }.count > 1 ? "Mulai bersamaan" : "Mulai lebih dulu"
    }

    private func card(_ index: Int) -> some View {
        let ticket = tickets[index], isPicked = index == (tickets.indices.contains(picked) ? picked : 0)
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        let count = comments.count { $0.ticketID == ticket.id && !$0.resolved }
        return Button { picked = index } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(ticket.id).font(.nail(12, .bold)).foregroundStyle(Theme.secondary)
                    Text(ticket.title).font(.nail(15, .bold))
                    Spacer(minLength: 4)
                    if ticket.isScreen { screenLabel }
                    if count > 0 {
                        Label("\(count)", systemImage: "text.bubble").font(.nail(12, .bold)).foregroundStyle(Theme.coralText)
                    }
                }
                if !ticket.body.isEmpty {
                    Text(ticket.body).font(.nail(13)).foregroundStyle(Theme.secondary).lineLimit(3)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                if readOnly {
                    Badge(ticket.statusLabel(in: job.workflow), tone: ticket.tone, symbol: ticket.symbol)
                        .padding(.leading, ticket.tone == .waiting ? 0 : -10)
                } else if !ticket.dependsOn.isEmpty {
                    Text("Menunggu \(names(ticket.dependsOn))").font(.nail(12)).foregroundStyle(Theme.secondary)
                }
            }
            .multilineTextAlignment(.leading)
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, minHeight: 84, maxHeight: .infinity, alignment: .topLeading)
            .contentShape(shape)
        }
        .buttonStyle(KitPressStyle(shape: shape, depth: isPicked ? .sunken : .raised, amount: 0.9))
        .anchorPreference(key: TicketSpot.self, value: .bounds) { [index: $0] }
        .accessibilityLabel(spoken(ticket, comments: count))
        .accessibilityAddTraits(isPicked ? .isSelected : [])
    }

    private var screenLabel: some View {
        Label("Layar", systemImage: "macwindow")
            .font(.nail(12, .bold))
            .foregroundStyle(Theme.coralText)
            .fixedSize()
    }

    private func spoken(_ ticket: Ticket, comments: Int) -> String {
        var parts = ["\(ticket.id) \(ticket.title)"]
        if ticket.isScreen { parts.append("layar dengan data tiruan") }
        if readOnly { parts.append(ticket.statusLabel(in: job.workflow)) }
        if !ticket.dependsOn.isEmpty { parts.append("menunggu \(names(ticket.dependsOn))") }
        if comments > 0 { parts.append("\(comments) komentar") }
        return parts.joined(separator: ", ")
    }

    /// Judul ticket yang ditunggu; id saja kalau ticketnya tidak ada.
    private func names(_ ids: [String]) -> String {
        ids.map { id in tickets.first { $0.id == id }?.title ?? id }.joined(separator: ", ")
    }

    /// Dari bawah ticket yang ditunggu ke atas ticket yang menunggu.
    private func lines(_ spots: [Int: Anchor<CGRect>], _ area: GeometryProxy) -> [[CGPoint]] {
        tickets.indices.flatMap { index -> [[CGPoint]] in
            guard let to = spots[index].map({ area[$0] }) else { return [] }
            return tickets[index].dependsOn.compactMap { id in
                guard let parent = tickets.firstIndex(where: { $0.id == id }),
                      let from = spots[parent].map({ area[$0] }), from.maxY < to.minY else { return nil }
                let bend = to.minY - Self.gap / 2
                return [CGPoint(x: from.midX, y: from.maxY), CGPoint(x: from.midX, y: bend),
                        CGPoint(x: to.midX, y: bend), CGPoint(x: to.midX, y: to.minY)]
            }
        }
    }

    // MARK: - Rincian

    private func detailCard(_ ticket: Ticket) -> some View {
        let points = specPointTitles(in: job.documents)
        return VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 12) {
                TicketTag(id: ticket.id)
                Text(ticket.title).font(.nail(16, .bold))
                if ticket.isScreen { screenLabel.help("Tampilannya dibuat lebih dulu dengan data tiruan") }
                Spacer(minLength: 8)
                if readOnly {
                    KitButton("Buka ticket", symbol: "arrow.up.forward") {
                        model.select(.ticket(job: job.id, id: ticket.id))
                    }
                }
            }
            section("Tujuan") {
                Text(ticket.body.isEmpty ? "Agent tidak menulis tujuannya." : ticket.body)
                    .foregroundStyle(ticket.body.isEmpty ? Theme.secondary : Theme.text)
            }
            section("Selesai kalau") {
                if ticket.doneWhen.isEmpty {
                    Text("Agent tidak menulis kriteria selesainya.").foregroundStyle(Theme.secondary)
                }
                ForEach(Array(ticket.doneWhen.enumerated()), id: \.offset) { _, line in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Circle().fill(Theme.coral).frame(width: 6, height: 6).offset(y: -3).accessibilityHidden(true)
                        Text(line)
                    }
                }
            }
            if !ticket.covers.isEmpty {
                section("Dari spec") {
                    ForEach(ticket.covers, id: \.self) { point in
                        Text(points[point].map { "\($0) (\(point))" } ?? point)
                    }
                }
            }
            if !ticket.dependsOn.isEmpty {
                section("Menunggu") { Text(names(ticket.dependsOn)) }
            }
        }
        .kitCard(padding: 22, radius: Theme.sectionRadius)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Rincian \(ticket.id) \(ticket.title)")
    }

    private func section(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.nail(12, .semibold)).foregroundStyle(Theme.secondary)
            content()
        }
        .font(.nail(14))
        .textSelection(.enabled)
        .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: - Komentar

    @ViewBuilder
    private var commentsCard: some View {
        if let ticket {
            CommentsCard(model: model, runner: runner, stage: stage,
                         items: comments.map { .init(id: $0.id, title: "\($0.ticketID) \($0.title)",
                                                     text: $0.text, resolved: $0.resolved) },
                         target: "\(ticket.id) \(ticket.title)", key: ticket.id, readOnly: readOnly,
                         add: { runner.comment(onTicket: ticket, text: $0) },
                         remove: { runner.removeTicketComment($0) })
        }
    }
}

/// Letak kartu di peta, menurut indeks ticket.
private struct TicketSpot: PreferenceKey {
    static let defaultValue: [Int: Anchor<CGRect>] = [:]
    static func reduce(value: inout [Int: Anchor<CGRect>], nextValue: () -> [Int: Anchor<CGRect>]) {
        value.merge(nextValue()) { $1 }
    }
}

private nonisolated struct TicketWires: Shape {
    let lines: [[CGPoint]]

    func path(in _: CGRect) -> Path {
        var path = Path()
        for line in lines { path.addLines(line) }
        return path
    }
}
