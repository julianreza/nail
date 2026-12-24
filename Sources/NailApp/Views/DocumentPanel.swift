import NailCore
import SwiftUI

/// Panel Dokumen: daftar dokumen pekerjaan di atas, isi markdown yang sedang dipilih
/// di bawahnya. Semua isinya berasal dari status pekerjaan, bukan dari tampilan.
struct DocumentPanel: View {
    let job: Job
    /// Dokumen yang harus dipilih lebih dulu, mis. tahap yang menunggu persetujuan.
    var preferred: String?

    /// Lebar panel; di jendela sempit panel ini menjadi inspector yang bisa ditutup.
    static let width: CGFloat = 268

    @State private var selection: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Dokumen").font(.nail(16, .bold))
            ScrollView {
                DocTree(nodes: nodes, selection: $selection, done: doneIDs)
                    .padding(.vertical, 2)
            }
            .frame(maxHeight: .infinity)
            ScrollView {
                if let content {
                    MarkdownText(content)
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .surface(RoundedRectangle(cornerRadius: 18, style: .continuous), .flat,
                                 fill: Theme.reading)
                } else {
                    Text("Belum ada dokumen. Isinya muncul setelah tahapnya selesai.")
                        .font(.nail(13))
                        .foregroundStyle(Theme.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .frame(maxHeight: .infinity)
        }
        .kitCard(padding: 22, radius: Theme.sectionRadius)
        .frame(width: Self.width)
        .frame(height: 560, alignment: .top)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Dokumen pekerjaan \(job.title)")
        .onAppear {
            if selection == nil { selection = preferredDocument ?? leaves.first?.id }
        }
        .onChange(of: preferred) { _, _ in
            if let preferredDocument { selection = preferredDocument }
        }
        // Pilihan milik satu pekerjaan: saat pindah pekerjaan atau daftar dokumennya
        // berubah, pilih ulang supaya tidak menampilkan "Belum ada dokumen" keliru.
        .onChange(of: job.id) { _, _ in resetSelection() }
        .onChange(of: docIDs) { _, _ in
            if let selection, docIDs.contains(selection) { return }
            resetSelection()
        }
    }

    private func resetSelection() {
        selection = preferredDocument ?? leaves.first?.id ?? nodes.first?.id
    }

    private var preferredDocument: String? {
        guard let preferred, leaves.contains(where: { $0.id == preferred }) else { return nil }
        return preferred
    }

    /// Id dokumen tahap, untuk memantau daftar yang berubah.
    private var docIDs: [String] {
        leaves.map(\.id) + (job.tickets.isEmpty ? [] : ["tickets"])
            + (job.tickets.contains { !$0.findings.isEmpty } ? ["review"] : [])
    }

    // MARK: - Daftar

    /// Dokumen tahap Percakapan dan Dokumen yang sudah ada, bernomor seperti
    /// `NN-<tahap>.md` di folder project (spec bagian 6).
    private var leaves: [DocNode] {
        var number = 0
        return job.workflow.stages.compactMap { stage in
            guard stage.kind == .document || stage.kind == .conversation else { return nil }
            number += 1
            guard job.documents[stage.id] != nil else { return nil }
            return DocNode(stage.id, "\(String(format: "%02d", number)) \(stage.name)")
        }
    }

    private var nodes: [DocNode] {
        var list = leaves
        if !job.tickets.isEmpty {
            list.append(DocNode("tickets", "tickets",
                                children: job.tickets.map { DocNode($0.id, "\($0.id) \($0.title)") }))
        }
        let reviewed = job.tickets.filter { !$0.findings.isEmpty }
        if !reviewed.isEmpty {
            list.append(DocNode("review", "review",
                                children: reviewed.map { DocNode("review-\($0.id)", "\($0.id) \($0.title)") }))
        }
        return list
    }

    /// Tahap yang sudah selesai atau dilewati, ditandai centang.
    private var doneIDs: Set<String> {
        Set(job.stageStatus.filter { $0.value == .done || $0.value == .skipped }.keys)
    }

    // MARK: - Isi

    private var content: String? {
        guard let selection else { return nil }
        if let text = job.documents[selection] { return text }
        let id = selection.replacingOccurrences(of: "review-", with: "")
        guard let ticket = job.tickets.first(where: { $0.id == id }) else { return nil }
        return ticketText(ticket)
    }

    private func ticketText(_ ticket: Ticket) -> String {
        var lines = ["# \(ticket.id) \(ticket.title)", ticket.statusLabel(in: job.workflow)]
        if !ticket.body.isEmpty {
            lines += ["", ticket.body]
        }
        if !ticket.findings.isEmpty {
            lines += [""] + ticket.findings.map { "- \($0)" }
        }
        return lines.joined(separator: "\n")
    }
}
