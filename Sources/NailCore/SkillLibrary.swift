import Foundation

/// Skill bawaan: satu folder per skill dengan `SKILL.md`.
public struct SkillLibrary: Sendable {
    private let directory: URL

    public init(directory: URL) { self.directory = directory }

    /// Isi skill tanpa front matter, atau nil kalau skill itu belum ditulis.
    public func text(_ id: String) -> String? {
        // Id datang dari alur buatan pemilik, jadi tidak boleh menunjuk ke luar foldernya.
        guard !id.isEmpty, id.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "-" }),
              let raw = try? String(contentsOf: directory.appendingPathComponent("\(id)/SKILL.md"), encoding: .utf8) else { return nil }
        var body = raw
        if raw.hasPrefix("---\n"), let end = raw.range(of: "\n---\n") { body = String(raw[end.upperBound...]) }
        body = body.trimmingCharacters(in: .whitespacesAndNewlines)
        return body.isEmpty ? nil : body
    }
}
