import Foundation

/// Satu baris di pencarian cepat.
public struct PaletteItem: Identifiable, Equatable, Sendable {
    public let id, title, subtitle: String

    public init(id: String, title: String, subtitle: String) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
    }
}

/// Mencari di judul dan subjudul tanpa peka huruf besar. Urutannya: awalan kata di judul,
/// awalan kata di subjudul, tengah kata di judul, tengah kata di subjudul. Yang setara
/// tetap sesuai urutan asal. Query kosong mengembalikan semuanya.
public func searchPalette(_ query: String, in items: [PaletteItem]) -> [PaletteItem] {
    let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !needle.isEmpty else { return items }
    var groups: [[PaletteItem]] = [[], [], [], []]
    for item in items {
        let title = matchKind(of: needle, in: item.title)
        let subtitle = matchKind(of: needle, in: item.subtitle)
        if title == .wordPrefix {
            groups[0].append(item)
        } else if subtitle == .wordPrefix {
            groups[1].append(item)
        } else if title == .middle {
            groups[2].append(item)
        } else if subtitle == .middle {
            groups[3].append(item)
        }
    }
    return groups.flatMap { $0 }
}

private enum MatchKind { case wordPrefix, middle }

private func matchKind(of needle: String, in text: String) -> MatchKind? {
    var start = text.startIndex
    var kind: MatchKind?
    while let found = text.range(of: needle, options: .caseInsensitive, range: start..<text.endIndex) {
        if found.lowerBound == text.startIndex { return .wordPrefix }
        let previous = text[text.index(before: found.lowerBound)]
        if !previous.isLetter && !previous.isNumber { return .wordPrefix }
        kind = .middle
        start = text.index(after: found.lowerBound)
    }
    return kind
}
