import NailCore
import SwiftUI

/// Dokumen satu tahap, menunggu persetujuan atau sudah selesai. Dokumen dengan poin bernomor
/// tampil sebagai daftar poin; yang lain tampil apa adanya.
struct StageDocumentView: View {
    let model: AppModel
    let runner: JobRunner
    let stage: Stage
    var readOnly = false

    var body: some View {
        if let text = runner.job.documents[stage.id], let spec = SpecDocument(text) {
            SpecView(model: model, runner: runner, stage: stage, spec: spec, readOnly: readOnly)
        } else {
            PlainDocumentView(model: model, runner: runner, stage: stage, readOnly: readOnly)
        }
    }
}

/// Dokumen tanpa poin bernomor, dengan komentar untuk seluruh dokumen.
private struct PlainDocumentView: View {
    let model: AppModel
    let runner: JobRunner
    let stage: Stage
    let readOnly: Bool

    @State private var width: CGFloat = 900

    private var working: Bool { !readOnly && runner.job.stageStatus[stage.id] == .running }

    var body: some View {
        let isWide = width >= 760
        let layout = isWide ? AnyLayout(HStackLayout(alignment: .top, spacing: 28))
                            : AnyLayout(VStackLayout(alignment: .leading, spacing: 22))
        layout {
            page
            if !readOnly || runner.documentComments[stage.id]?.isEmpty == false {
                DocumentComments(model: model, runner: runner, stage: stage, section: "", readOnly: readOnly)
                    .frame(width: isWide ? 290 : nil)
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }

    private var page: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(stage.name).font(.nail(16, .bold))
            if let text = runner.job.documents[stage.id] {
                MarkdownText(text.droppingTitle(stage.name))
                    .padding(20)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .surface(RoundedRectangle(cornerRadius: 18, style: .continuous), .flat, fill: Theme.reading)
                    .opacity(working ? 0.45 : 1)
                    .overlay { if working { ThinkingLoader(phase: "Merevisi \(stage.name)") } }
            } else {
                EmptyState(title: "Dokumen belum ada",
                           detail: "Isi muncul setelah agent selesai menulis.",
                           symbol: "doc.text")
            }
        }
        .kitCard(padding: 22, radius: Theme.sectionRadius)
        // Baris yang terlalu panjang sulit dibaca.
        .frame(maxWidth: 760, alignment: .topLeading)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Dokumen \(stage.name), \(readOnly ? "selesai" : "menunggu persetujuan")")
    }
}

/// Komentar pada satu bagian dokumen; bagian kosong berarti seluruh dokumen.
private struct DocumentComments: View {
    let model: AppModel
    let runner: JobRunner
    let stage: Stage
    let section: String
    let readOnly: Bool

    var body: some View {
        let whole = "Seluruh \(stage.name)"
        CommentsCard(model: model, runner: runner, stage: stage,
                     items: (runner.documentComments[stage.id] ?? []).map {
                         .init(id: $0.id, title: $0.section.isEmpty ? whole : $0.section, text: $0.text, resolved: $0.resolved)
                     },
                     target: section.isEmpty ? whole : section, key: section, readOnly: readOnly,
                     add: { runner.comment(onSection: section, text: $0, stageID: stage.id) },
                     remove: { runner.removeDocumentComment($0, stageID: stage.id) })
    }
}

/// Spec sebagai daftar poin: tujuan di atas, poin beserta ticketnya, dan rincian poin terpilih.
///
/// Selama menunggu persetujuan, tiap poin bisa dikomentari; baris terakhir untuk hal yang tidak
/// terikat satu poin, misalnya tujuan atau poin baru.
private struct SpecView: View {
    let model: AppModel
    let runner: JobRunner
    let stage: Stage
    let spec: SpecDocument
    let readOnly: Bool

    /// Nil berarti seluruh spec.
    @State private var picked: String?
    @State private var width: CGFloat = 900

    init(model: AppModel, runner: JobRunner, stage: Stage, spec: SpecDocument, readOnly: Bool) {
        self.model = model
        self.runner = runner
        self.stage = stage
        self.spec = spec
        self.readOnly = readOnly
        _picked = State(initialValue: spec.points.first?.id)
    }

    private var job: Job { runner.job }
    private var working: Bool { !readOnly && job.stageStatus[stage.id] == .running }
    private var comments: [DocComment] { runner.documentComments[stage.id] ?? [] }
    /// Poin yang hilang setelah revisi kembali ke poin pertama.
    private var point: SpecPoint? {
        picked.map { id in spec.points.first { $0.id == id } ?? spec.points[0] }
    }
    /// Rencana ticket yang belum disetujui belum bisa dibuka per ticket.
    private var ticketsAreOpen: Bool {
        job.workflow.stages.first { $0.kind == .ticketSplit }.map { job.stageStatus[$0.id] == .done } ?? false
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            goalCard
            if width >= 760 {
                HStack(alignment: .top, spacing: 28) {
                    VStack(alignment: .leading, spacing: 22) {
                        pointsCard
                        rest
                    }
                    .frame(maxWidth: .infinity)
                    VStack(alignment: .leading, spacing: 22) { side }
                        .frame(width: 340)
                }
            } else {
                pointsCard
                side
                rest
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }

    // MARK: - Tujuan

    private var goalCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Tujuan").font(.nail(12, .semibold)).foregroundStyle(Theme.secondary)
            Text(spec.goal.isEmpty ? "Agent tidak menulis tujuannya." : spec.goal)
                .font(.nail(18, .semibold))
                .foregroundStyle(spec.goal.isEmpty ? Theme.secondary : Theme.text)
                .textSelection(.enabled)
            Text(summary).font(.nail(13)).foregroundStyle(Theme.secondary).padding(.top, 4)
        }
        .fixedSize(horizontal: false, vertical: true)
        .kitCard(padding: 22, radius: Theme.sectionRadius)
        .accessibilityElement(children: .combine)
    }

    private var summary: String {
        let count = "\(spec.points.count) poin"
        guard !job.tickets.isEmpty else { return count }
        let missing = spec.points.filter { tickets(for: $0).isEmpty }.map(\.id)
        return missing.isEmpty ? "\(count), semuanya sudah punya ticket"
                               : "\(count), \(missing.joined(separator: ", ")) belum punya ticket"
    }

    private func tickets(for point: SpecPoint) -> [Ticket] {
        job.tickets.filter { $0.covers.contains(point.id) }
    }

    // MARK: - Daftar poin

    private var pointsCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Poin").font(.nail(16, .bold))
            VStack(spacing: 12) {
                ForEach(spec.points, id: \.id) { point in
                    row(point.id, id: point.id, title: point.title,
                        note: point.doneWhen.isEmpty ? "Belum ada kriteria selesai" : "\(point.doneWhen.count) kriteria selesai",
                        section: point.section, tickets: job.tickets.isEmpty ? nil : tickets(for: point))
                }
                if !readOnly {
                    row(nil, id: nil, title: "Seluruh \(stage.name)", note: "Tujuan, batasan, atau poin baru",
                        section: "", tickets: nil)
                }
            }
            .opacity(working ? 0.45 : 1)
            .overlay { if working { ThinkingLoader(phase: "Merevisi \(stage.name)") } }
        }
        .kitCard(padding: 22, radius: Theme.sectionRadius)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Daftar poin")
    }

    private func row(_ label: String?, id: String?, title: String, note: String, section: String,
                     tickets: [Ticket]?) -> some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        let isPicked = point?.id == id
        let count = comments.count { $0.section == section && !$0.resolved }
        return Button { picked = id } label: {
            HStack(spacing: 12) {
                Group {
                    if let label { Text(label).font(.nail(12, .bold)) } else { Image(systemName: "text.bubble") }
                }
                .foregroundStyle(Theme.secondary)
                .frame(width: 30, alignment: .leading)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.nail(15, .bold))
                    Text(note).font(.nail(12)).foregroundStyle(Theme.secondary)
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                if count > 0 {
                    Label("\(count)", systemImage: "text.bubble").font(.nail(12, .bold)).foregroundStyle(Theme.coralText)
                }
                if let tickets {
                    if tickets.isEmpty {
                        Badge("Belum ada ticket", tone: .danger)
                    } else {
                        Text(tickets.map(\.id).joined(separator: ", ")).font(.nail(12, .bold)).foregroundStyle(Theme.secondary)
                    }
                }
            }
            .multilineTextAlignment(.leading)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 58, alignment: .leading)
            .contentShape(shape)
        }
        .buttonStyle(KitPressStyle(shape: shape, depth: isPicked ? .sunken : .raised, amount: 0.9))
        .accessibilityLabel([label.map { "\($0) \(title)" } ?? title, note,
                             tickets.map { $0.isEmpty ? "belum ada ticket" : "ticket " + $0.map(\.id).joined(separator: ", ") },
                             count > 0 ? "\(count) komentar" : nil].compactMap { $0 }.joined(separator: ", "))
        .accessibilityAddTraits(isPicked ? .isSelected : [])
    }

    // MARK: - Rincian

    @ViewBuilder
    private var side: some View {
        if let point { detailCard(point) }
        if !readOnly || !comments.isEmpty {
            DocumentComments(model: model, runner: runner, stage: stage, section: point?.section ?? "", readOnly: readOnly)
        }
    }

    private func detailCard(_ point: SpecPoint) -> some View {
        let tickets = tickets(for: point)
        return VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 2) {
                Text(point.id).font(.nail(12, .bold)).foregroundStyle(Theme.secondary)
                Text(point.title).font(.nail(16, .bold)).textSelection(.enabled)
            }
            if !point.note.isEmpty { MarkdownText(point.note) }
            VStack(alignment: .leading, spacing: 6) {
                Text("Selesai kalau").font(.nail(12, .semibold)).foregroundStyle(Theme.secondary)
                if point.doneWhen.isEmpty {
                    Text("Agent tidak menulis kriteria selesainya.").font(.nail(14)).foregroundStyle(Theme.secondary)
                } else {
                    MarkdownText(point.doneWhen.map { "- \($0)" }.joined(separator: "\n"))
                }
            }
            if !tickets.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Dikerjakan di").font(.nail(12, .semibold)).foregroundStyle(Theme.secondary)
                    ForEach(Array(tickets.enumerated()), id: \.offset) { _, ticket in
                        if ticketsAreOpen {
                            KitButton("\(ticket.id) \(ticket.title)", symbol: "arrow.up.forward", compact: true) {
                                model.select(.ticket(job: job.id, id: ticket.id))
                            }
                            .help("Buka ticket ini")
                        } else {
                            Text("\(ticket.id) \(ticket.title)").font(.nail(14))
                        }
                    }
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .kitCard(padding: 22, radius: Theme.sectionRadius)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Rincian \(point.section)")
    }

    // MARK: - Bagian lain

    @ViewBuilder
    private var rest: some View {
        if !spec.excluded.isEmpty { textCard("Tidak termasuk", spec.excluded) }
        ForEach(Array(spec.others.enumerated()), id: \.offset) { _, section in
            textCard(section.title.isEmpty ? "Pengantar" : section.title, section.text)
        }
    }

    private func textCard(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.nail(16, .bold))
            MarkdownText(text)
        }
        .kitCard(padding: 22, radius: Theme.sectionRadius)
    }
}
