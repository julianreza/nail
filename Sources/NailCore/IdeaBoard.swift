import Foundation

/// Draf Brainstorm atau Grill me yang dibaca menjadi papan ide.
///
/// Nil kalau tidak ada bagian yang dikenali; layarnya lalu memakai tampilan dokumen biasa.
/// Bagian lain masuk `others`, supaya tidak ada isi yang hilang.
public struct IdeaBoard: Equatable, Sendable {
    public struct Section: Equatable, Sendable {
        public let title: String
        public var text: String
    }

    public private(set) var problem = ""
    public private(set) var build = ""
    /// Yang dikatakan atau dipilih pemilik.
    public private(set) var decisions: [String] = []
    /// Yang diputuskan agent sendiri.
    public private(set) var assumptions: [String] = []
    /// Yang diterima pemilik di Grill me.
    public private(set) var risks: [String] = []
    public private(set) var open: [String] = []
    public private(set) var excluded: [String] = []
    public private(set) var others: [Section] = []

    public init?(_ text: String) {
        var heading = ""
        var isFirstLine = true
        // Bagian yang hanya berisi "(belum ada)" tetap dikenali, tetapi tidak menjadi butir.
        var isBoard = false
        for raw in text.components(separatedBy: "\n") {
            let line = raw.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty else { continue }
            defer { isFirstLine = false }
            let marks = line.prefix { $0 == "#" }.count
            if (1...2).contains(marks), line.dropFirst(marks).first == " " {
                // Judul dokumen, misalnya "# Brainstorm", sudah menjadi judul layarnya.
                heading = isFirstLine && marks == 1 ? "" : line.dropFirst(marks).trimmingCharacters(in: Self.decoration)
                continue
            }
            let isNested = raw.first?.isWhitespace == true
            let section = heading.lowercased()
            if Self.sections.contains(section) {
                isBoard = true
                if Self.isPlaceholder(line) { continue }
            }
            switch section {
            case "masalah dan pemakai", "masalah": Self.add(line, to: &problem)
            case "yang dibangun": Self.add(line, to: &build)
            case "keputusan": Self.add(line, isNested: isNested, to: &decisions)
            case "asumsi": Self.add(line, isNested: isNested, to: &assumptions)
            case "risiko": Self.add(line, isNested: isNested, to: &risks)
            case "masih terbuka": Self.add(line, isNested: isNested, to: &open)
            case "tidak termasuk": Self.add(line, isNested: isNested, to: &excluded)
            default:
                if others.last?.title == heading {
                    others[others.count - 1].text += "\n" + line
                } else {
                    others.append(Section(title: heading, text: line))
                }
            }
        }
        guard isBoard else { return nil }
    }

    private static let sections: Set = [
        "masalah dan pemakai", "masalah", "yang dibangun", "keputusan", "asumsi", "risiko", "masih terbuka", "tidak termasuk",
    ]

    /// "- (belum ada)" dan "_(belum ada keputusan baru)_" dari agent. Tanpa kurung, itu kalimat biasa.
    private static func isPlaceholder(_ line: String) -> Bool {
        line.wholeMatch(of: /(?:[-*]\s+)?[_*]*\((?i:belum|tidak) ada[^()]*\)[_*]*\.?/) != nil
    }

    private static let decoration = CharacterSet(charactersIn: "*: ")

    private static func add(_ line: String, to text: inout String) {
        text = text.isEmpty ? line : text + "\n" + line
    }

    /// Baris yang menjorok melanjutkan butir di atasnya.
    private static func add(_ line: String, isNested: Bool, to items: inout [String]) {
        if isNested, !items.isEmpty {
            items[items.count - 1] += "\n" + line
        } else if let bullet = line.firstMatch(of: /^(?:[-*]|\d+[.)])\s+(.+)$/) {
            items.append(String(bullet.1))
        } else {
            items.append(line)
        }
    }
}

extension IdeaBoard {
    /// Satu butir papan: judul pendek untuk cabangnya, dan sisanya sebagai penjelasan.
    public struct Point: Equatable, Sendable {
        /// Tanpa titik penutup. Boleh berisi Markdown sebaris.
        public let title: String
        public let detail: String?
        /// Bunyi aslinya di draf.
        public let text: String

        public init(_ text: String) {
            self.text = text
            let first = String(text.prefix { $0 != "\n" }), below = text.dropFirst(first.count + 1)
            let (title, rest) = Self.lead(first) ?? Self.sentence(first)
            self.title = title
            let detail = [rest, String(below)].filter { !$0.isEmpty }.joined(separator: "\n")
            self.detail = detail.isEmpty ? nil : detail
        }

        /// `**Judul:** penjelasan`. Kata tebal di awal kalimat biasa bukan judul.
        private static func lead(_ line: String) -> (String, String)? {
            guard let match = line.firstMatch(of: /^\*\*([^*]+)\*\*(.*)$/) else { return nil }
            let bold = match.1, rest = match.2.trimmingCharacters(in: .whitespaces)
            let closes = [":", ".", "?"].contains { bold.hasSuffix($0) }
            guard closes || rest.isEmpty || rest.hasPrefix(":") || rest.firstMatch(of: /^\([^)]*\):/) != nil else { return nil }
            let title = trimmed(String(bold))
            guard !title.isEmpty else { return nil }
            return (title, rest.hasPrefix(":") ? rest.dropFirst().trimmingCharacters(in: .whitespaces) : rest)
        }

        /// Kalimat pertama. "1.4", `README.md`, dan "mis. Firebase" tidak mengakhiri kalimat.
        fileprivate static func sentence(_ line: String) -> (String, String) {
            for end in line.matches(of: /[.?!]\s+(?=[\p{Lu}*`"(])/) {
                let head = line[..<end.range.lowerBound]
                let word = head.split(separator: " ").last?.lowercased() ?? ""
                let isOpen = head.count { $0 == "`" } % 2 == 1 || head.components(separatedBy: "**").count % 2 == 0
                if isOpen || ["mis", "misalnya", "dll", "dsb", "no", "vs"].contains(word.trimmingCharacters(in: .punctuationCharacters)) { continue }
                return (trimmed(String(line[...end.range.lowerBound])), String(line[end.range.upperBound...]))
            }
            return (trimmed(line), "")
        }

        private static func trimmed(_ title: String) -> String {
            title.trimmingCharacters(in: CharacterSet(charactersIn: ":. "))
        }
    }

    /// Baris pertama Yang dibangun, kalau itu kalimat dan bukan langkah atau judul alurnya.
    public var idea: String? { split.idea }
    /// Sisa Yang dibangun: langkah atau alur pemakainya.
    public var flow: String { split.flow }

    private var split: (idea: String?, flow: String) {
        let first = String(build.prefix { $0 != "\n" }), below = String(build.dropFirst(first.count + 1))
        let isStep = first.firstMatch(of: /^(?:[-*]\s|\d+[.)]\s|#)/) != nil
        // Baris tebal tanpa titik adalah judul alur, misalnya "**Alur kasir**".
        let isHeading = first.wholeMatch(of: /\*\*[^*]*[^*.]\*\*:?/) != nil && !below.isEmpty
        guard !first.isEmpty, !isStep, !isHeading else { return (nil, build) }
        let point = Point(first)
        return (point.title, [point.detail ?? "", below].filter { !$0.isEmpty }.joined(separator: "\n"))
    }
}

extension IdeaBoard {
    /// Isi satu kartu ringkas: paling banyak dua butir, beserta jumlah seluruhnya.
    public struct Summary: Equatable, Sendable {
        public enum Kind: Equatable, Sendable { case build, decisions, assumptions, risks, open }
        public let kind: Kind
        public let items: [String]
        public let total: Int
    }

    /// Kartu kosong tidak ikut.
    public var summary: [Summary] {
        let all: [(Summary.Kind, [String])] = [
            (.build, build.isEmpty ? [] : [idea ?? build]), (.decisions, decisions), (.assumptions, assumptions),
            (.risks, risks), (.open, open),
        ]
        return all
            .filter { !$0.1.isEmpty }
            .map { Summary(kind: $0.0, items: $0.1.prefix(2).map { $0 == build ? $0 : Point($0).title }, total: $0.1.count) }
    }
}

/// Pesan koreksi untuk satu asumsi, atau `nil` kalau koreksinya kosong.
///
/// Pesan apa pun menutup pertanyaan yang sedang tampil. Karena itu jawaban yang sudah dipilih
/// ikut dikirim, dan yang belum dijawab disebut supaya agent bisa menanyakannya lagi.
public func correctionReply(to assumption: String, correction: String, questions: [AgentQuestion],
                            answers: [Int: QuestionAnswer]) -> String? {
    let correction = correction.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !correction.isEmpty else { return nil }
    let subject = assumption.prefix { $0 != "\n" }
    let unanswered = questions.indices.filter { answers[$0]?.value.isEmpty != false }.map { "- \(questions[$0].text)" }
    return ["Koreksi asumsi \"\(subject)\": \(correction)",
            questionReply(questions, answers: answers),
            unanswered.isEmpty ? nil : "Belum saya jawab:\n" + unanswered.joined(separator: "\n")]
        .compactMap { $0 }.joined(separator: "\n\n")
}
