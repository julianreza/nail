import Foundation

/// Perubahan satu file dari keluaran `git diff`, siap ditampilkan.
public struct DiffText: Equatable, Sendable {
    public enum Kind: Sendable { case added, removed, same, gap }

    public struct Line: Equatable, Sendable {
        public let kind: Kind
        public let text: String
    }

    public private(set) var lines: [Line] = []
    /// Jumlah sebenarnya, juga kalau barisnya dipotong.
    public private(set) var added = 0, removed = 0
    public private(set) var isCut = false

    /// Yang lebih panjang tidak nyaman dibaca di sini dan memperlambat layar.
    public static let limit = 2000

    public init(_ diff: String) {
        var isInside = false
        for line in diff.split(separator: "\n", omittingEmptySubsequences: false) {
            // Baris isi selalu diawali spasi, + atau -, jadi yang ini pasti dari git.
            if line.hasPrefix("@@") {
                if isInside { add(.gap, "") }
                isInside = true
                continue
            }
            guard isInside, let mark = line.first else { continue }
            let text = String(line.dropFirst())
            switch mark {
            case "+":
                added += 1
                add(.added, text)
            case "-":
                removed += 1
                add(.removed, text)
            case " ": add(.same, text)
            default: break
            }
        }
    }

    private mutating func add(_ kind: Kind, _ text: String) {
        guard lines.count < Self.limit else { return isCut = true }
        lines.append(Line(kind: kind, text: text))
    }

    /// Mis. "2 baris baru, 1 dihapus". Kosong kalau tidak ada baris yang berubah.
    public var summary: String {
        [added > 0 ? "\(added) baris baru" : nil, removed > 0 ? "\(removed) dihapus" : nil].compactMap(\.self).joined(separator: ", ")
    }
}
