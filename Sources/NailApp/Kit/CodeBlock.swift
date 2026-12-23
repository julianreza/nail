import SwiftUI

/// Blok kode di permukaan datar supaya mudah dibaca, dengan nomor baris dan
/// tombol salin. Kata kuncinya diberi warna coral.
struct CodeBlock: View {
    let code: String
    var filename: String?
    var highlighted: Set<Int> = []

    @State private var copied = false

    init(_ code: String, filename: String? = nil, highlighted: Set<Int> = []) {
        self.code = code
        self.filename = filename
        self.highlighted = highlighted
    }

    private static let keywords: Set<String> = [
        "const", "let", "var", "func", "function", "if", "else", "return", "await", "async",
        "for", "while", "struct", "class", "public", "private", "import", "guard", "throw", "try",
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Text(filename ?? "Kode").font(.nail(13)).foregroundStyle(Theme.secondary)
                Spacer(minLength: 8)
                IconButton(systemImage: copied ? "checkmark" : "doc.on.doc",
                           help: copied ? "Tersalin" : "Salin", size: 32) {
                    copied = true
                }
            }
            .padding(.leading, 14)
            .padding(.trailing, 6)
            .padding(.vertical, 2)

            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
                    HStack(alignment: .top, spacing: 10) {
                        Text("\(index + 1)")
                            .font(.nailMono(12))
                            .foregroundStyle(Theme.gutter)
                            .frame(width: 30, alignment: .trailing)
                        text(for: line)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 2)
                    .background(highlighted.contains(index + 1) ? Theme.highlight : .clear)
                }
            }
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .surface(RoundedRectangle(cornerRadius: 18, style: .continuous), .flat, fill: Theme.reading)
        }
        .padding(6)
        .surface(RoundedRectangle(cornerRadius: 24, style: .continuous), .sunken, amount: 1)
    }

    private var lines: [String] {
        code.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
    }

    /// Warna kata kunci seperlunya; sisanya teks biasa.
    private func text(for line: String) -> Text {
        var result = Text("")
        for part in line.split(separator: " ", omittingEmptySubsequences: false) {
            let word = String(part)
            let isKeyword = Self.keywords.contains(word.trimmingCharacters(in: .punctuationCharacters))
            result = result + Text(word + " ")
                .foregroundColor(isKeyword ? Theme.coralText : Theme.text)
                .font(.nailMono(12))
        }
        return result
    }
}
