import Foundation

/// Komentar pemilik pada satu bagian dokumen.
public struct DocComment: Identifiable, Codable, Hashable, Sendable {
    public let id: UUID
    public let section: String
    public var text: String
    public var resolved: Bool

    public init(id: UUID = UUID(), section: String, text: String, resolved: Bool = false) {
        self.id = id
        self.section = section
        self.text = text
        self.resolved = resolved
    }
}

/// Pesan "Minta revisi" untuk agent, dikelompokkan per bagian sesuai urutan kemunculannya.
/// Nil kalau tidak ada komentar terbuka yang berisi.
public func revisionMessage(for comments: [DocComment], subject: String = "dokumen") -> String? {
    var sections: [String] = []
    var lines: [String: [String]] = [:]
    for comment in comments where !comment.resolved {
        let text = comment.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { continue }
        if lines[comment.section] == nil { sections.append(comment.section) }
        lines[comment.section, default: []].append("- " + text.replacingOccurrences(of: "\n", with: "\n  "))
    }
    guard !sections.isEmpty else { return nil }
    let blocks = sections.map { section in
        let heading = section.isEmpty ? "Bagian umum:" : "Bagian \"\(section)\":"
        return ([heading] + (lines[section] ?? [])).joined(separator: "\n")
    }
    return (["Tolong revisi \(subject) ini sesuai komentar berikut."] + blocks).joined(separator: "\n\n")
}
