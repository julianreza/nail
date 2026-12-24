import NailCore
import SwiftUI

/// Panel Dokumen: daftar dokumen pekerjaan di atas, isi markdown yang sedang dipilih
/// di bawahnya. Semua isinya berasal dari status pekerjaan, bukan dari tampilan.
struct DocumentPanel: View {
    let job: Job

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
            if selection == nil { selection = leaves.first?.id }
        }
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

/// Markdown sederhana: judul, butir, dan teks. Cukup untuk dokumen tahap; penyunting
/// penuh menyusul bersama layar Dokumen.
private struct MarkdownText: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                row(line)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var lines: [String] {
        text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
    }

    @ViewBuilder
    private func row(_ line: String) -> some View {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty {
            Spacer().frame(height: 2)
        } else if trimmed.hasPrefix("### ") {
            inline(trimmed.dropFirst(4), size: 13, weight: .bold)
        } else if trimmed.hasPrefix("## ") {
            inline(trimmed.dropFirst(3), size: 14, weight: .bold)
        } else if trimmed.hasPrefix("# ") {
            inline(trimmed.dropFirst(2), size: 16, weight: .bold)
        } else if trimmed.hasPrefix("- ") || trimmed.hasPrefix("* ") {
            HStack(alignment: .top, spacing: 8) {
                Text("•").font(.nail(13))
                inline(trimmed.dropFirst(2), size: 13, weight: .regular)
            }
        } else {
            inline(trimmed, size: 13, weight: .regular)
        }
    }

    private func inline(_ line: some StringProtocol, size: CGFloat, weight: Font.Weight) -> some View {
        Text(attributed(line))
            .font(.nail(size, weight))
            .foregroundStyle(Theme.text)
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Teks tebal, miring, dan kode di dalam baris dibaca markdown standar.
    private func attributed(_ line: some StringProtocol) -> AttributedString {
        (try? AttributedString(markdown: String(line))) ?? AttributedString(String(line))
    }
}
