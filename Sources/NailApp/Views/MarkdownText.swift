import SwiftUI

/// Markdown sederhana: judul, butir, dan teks. Cukup untuk dokumen tahap dan draf
/// percakapan; penyunting penuh menyusul bersama layar Dokumen.
struct MarkdownText: View {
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
}
