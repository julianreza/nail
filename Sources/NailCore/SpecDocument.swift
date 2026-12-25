import Foundation

/// Satu poin spec beserta kriteria selesainya.
public struct SpecPoint: Equatable, Sendable {
    public let id: String
    public let title: String
    /// Butir di bawah poinnya.
    public var doneWhen: [String] = []
    /// Teks lain di bawah poinnya.
    public var note = ""

    /// Nama bagian di komentar dan di pesan revisi.
    public var section: String { "\(id) \(title)" }
}

/// Dokumen Spec yang dibaca menjadi tujuan, poin, dan batasannya.
///
/// Nil kalau dokumennya tidak memiliki poin bernomor atau nomornya ganda; layarnya lalu memakai
/// tampilan dokumen biasa. Teks yang tidak dikenali masuk `others`, supaya tidak ada isi yang hilang.
public struct SpecDocument: Equatable, Sendable {
    public struct Section: Equatable, Sendable {
        public let title: String
        public var text: String
    }

    public private(set) var goal = ""
    public private(set) var points: [SpecPoint] = []
    public private(set) var excluded = ""
    public private(set) var others: [Section] = []

    public init?(_ text: String) {
        var heading = ""
        /// Tingkat judul poin yang sedang dibaca; 0 untuk poin yang ditulis sebagai baris biasa.
        var pointLevel: Int?
        var pointIndent: Int?

        for raw in text.components(separatedBy: "\n") {
            let line = raw.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty else { continue }
            let indent = raw.prefix { $0 == " " || $0 == "\t" }.count
            let marks = line.prefix { $0 == "#" }.count
            let level = marks > 0 && line.dropFirst(marks).first == " " ? marks : 0
            let isProse = Self.isGoal(heading) || Self.isExcluded(heading)

            // Poin sebagai judul selalu poin; sebagai baris, hanya di luar Tujuan dan Tidak termasuk,
            // dan tidak lebih menjorok dari poin pertama.
            if let (id, title) = specPoint(in: line),
               level > 0 || (!isProse && indent <= pointIndent ?? indent) {
                points.append(SpecPoint(id: id, title: title))
                pointLevel = level
                if level == 0 { pointIndent = pointIndent ?? indent }
                if level > 0, isProse { heading = "" }
                continue
            }
            if level > 0 {
                let title = line.dropFirst(level).trimmingCharacters(in: .whitespaces)
                if let pointLevel, pointLevel > 0, level > pointLevel {
                    if !Self.isCriteria(title) { addNote(title) }
                    continue
                }
                pointLevel = nil
                // Judul dokumen, misalnya "# Spec", sudah menjadi judul layarnya.
                heading = level == 1 && points.isEmpty && goal.isEmpty && others.isEmpty ? "" : title
                continue
            }
            if pointLevel != nil {
                if let bullet = line.firstMatch(of: /^[-*]\s+(?:\[[ xX]\]\s+)?(.+)$/) {
                    points[points.count - 1].doneWhen.append(String(bullet.1))
                } else if !Self.isCriteria(line) {
                    addNote(line)
                }
            } else if Self.isGoal(heading) {
                goal = goal.isEmpty ? line : goal + "\n" + line
            } else if Self.isExcluded(heading) {
                excluded = excluded.isEmpty ? line : excluded + "\n" + line
            } else if others.last?.title == heading {
                others[others.count - 1].text += "\n" + line
            } else {
                others.append(Section(title: heading, text: line))
            }
        }
        guard !points.isEmpty, Set(points.map(\.id)).count == points.count else { return nil }
    }

    private mutating func addNote(_ line: String) {
        let old = points[points.count - 1].note
        points[points.count - 1].note = old.isEmpty ? line : old + "\n" + line
    }

    private static func isGoal(_ title: String) -> Bool { title.lowercased() == "tujuan" }

    private static func isExcluded(_ title: String) -> Bool {
        ["tidak termasuk", "di luar cakupan", "batasan"].contains(title.lowercased())
    }

    private static func isCriteria(_ title: String) -> Bool {
        ["selesai kalau", "kriteria selesai"].contains(
            title.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "*: ")))
    }
}

/// Nomor dan bunyi poin di satu baris, misalnya "S2 Bayar dengan QRIS" atau "- **S2**: Bayar".
func specPoint(in line: some StringProtocol) -> (id: String, title: String)? {
    guard let match = String(line).firstMatch(
        of: /^\s*(?:[-*#]+\s+)?\**(S\d+)\**[.:)]?\**\s+(?:[-–—]\s+)?(\S.*)$/) else { return nil }
    var title = String(match.2).trimmingCharacters(in: .whitespaces)
    // "**S2 Bayar**": tanda tebal pembukanya sudah terbaca sebelum nomornya.
    if title.hasSuffix("**"), !title.dropLast(2).contains("**") { title = String(title.dropLast(2)) }
    return (String(match.1), title)
}
