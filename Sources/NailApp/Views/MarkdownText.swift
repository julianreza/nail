import SwiftUI

/// Markdown sederhana: judul, butir, blok kode, dan teks. Cukup untuk dokumen tahap dan draf
/// percakapan; penyunting penuh menyusul bersama layar Dokumen.
struct MarkdownText: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
                switch block {
                case .line(let line): row(line)
                case .code(let code): codeBlock(code)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private enum Block { case line(String), code(String) }

    /// Isi di antara dua pagar tiga backtick menjadi satu blok; pagar yang tidak ditutup berlaku sampai akhir.
    private var blocks: [Block] {
        var blocks: [Block] = []
        var code: [String]?
        for line in text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init) {
            if line.trimmingCharacters(in: .whitespaces).hasPrefix("```") {
                if let lines = code { blocks.append(.code(lines.joined(separator: "\n"))) }
                code = code == nil ? [] : nil
            } else if code != nil {
                code?.append(line)
            } else {
                blocks.append(.line(line))
            }
        }
        if let code, !code.isEmpty { blocks.append(.code(code.joined(separator: "\n"))) }
        return blocks
    }

    private func codeBlock(_ code: String) -> some View {
        Text(verbatim: code)
            .font(.nailMono(12))
            .foregroundStyle(Theme.text)
            .textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.skeleton.opacity(0.55), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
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
        Text(Self.attributed(line))
            .font(.nail(size, weight))
            .foregroundStyle(Theme.text)
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Teks tebal, miring, dan kode di dalam baris dibaca markdown standar.
    static func attributed(_ line: some StringProtocol) -> AttributedString {
        (try? AttributedString(markdown: String(line))) ?? AttributedString(String(line))
    }

    /// Beberapa baris dalam satu `Text`, untuk kartu yang membatasi jumlah barisnya.
    static func preview(_ text: String) -> AttributedString {
        let lines = text.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.hasPrefix("```") }.map { line in
            let isBullet = line.hasPrefix("- ") || line.hasPrefix("* ")
            return isBullet ? "• " + line.dropFirst(2) : line.hasPrefix("#") ? String(line.drop { $0 == "#" || $0 == " " }) : line
        }
        let joined = lines.joined(separator: "\n")
        return (try? AttributedString(markdown: joined, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(joined)
    }
}
