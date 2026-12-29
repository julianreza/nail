import Foundation

/// Draf Brainstorm yang dibaca menjadi papan ide.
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
    public private(set) var open: [String] = []
    public private(set) var excluded: [String] = []
    public private(set) var others: [Section] = []

    public init?(_ text: String) {
        var heading = ""
        var isFirstLine = true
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
            switch heading.lowercased() {
            case "masalah dan pemakai", "masalah": Self.add(line, to: &problem)
            case "yang dibangun": Self.add(line, to: &build)
            case "keputusan": Self.add(line, isNested: isNested, to: &decisions)
            case "asumsi": Self.add(line, isNested: isNested, to: &assumptions)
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
        guard !(problem.isEmpty && build.isEmpty && decisions.isEmpty && assumptions.isEmpty
                && open.isEmpty && excluded.isEmpty) else { return nil }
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
    /// Isi satu kartu ringkas: paling banyak dua butir, beserta jumlah seluruhnya.
    public struct Summary: Equatable, Sendable {
        public enum Kind: Equatable, Sendable { case build, decisions, assumptions, open }
        public let kind: Kind
        public let items: [String]
        public let total: Int
    }

    /// Kartu kosong tidak ikut.
    public var summary: [Summary] {
        let all: [(Summary.Kind, [String])] = [
            (.build, build.isEmpty ? [] : [build]), (.decisions, decisions), (.assumptions, assumptions), (.open, open),
        ]
        return all
            .filter { !$0.1.isEmpty }
            .map { Summary(kind: $0.0, items: Array($0.1.prefix(2)), total: $0.1.count) }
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
