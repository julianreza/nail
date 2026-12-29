import Foundation

/// Satu pertanyaan agent beserta pilihan jawabannya. Pilihan boleh kosong; pemilik selalu bisa menulis sendiri.
public struct AgentQuestion: Codable, Hashable, Sendable {
    public static let maxQuestions = 3
    public static let maxOptions = 4
    public static let maxEffects = 2

    public let text: String
    /// Mengapa ditanyakan. Pertanyaan yang tersimpan sebelum ada pohon keputusan tidak memilikinya.
    public let why: String?
    public let options: [String]
    /// Akibat memilih, menurut teks pilihannya.
    public let effects: [String: [String]]

    public init(_ text: String, why: String? = nil, options: [String], effects: [String: [String]] = [:]) {
        self.text = text
        self.why = why
        self.options = options
        self.effects = effects
    }

    private enum CodingKeys: String, CodingKey { case text, why, options, effects }

    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        text = try values.decode(String.self, forKey: .text)
        why = try values.decodeIfPresent(String.self, forKey: .why)
        options = try values.decode([String].self, forKey: .options)
        effects = try values.decodeIfPresent([String: [String]].self, forKey: .effects) ?? [:]
    }

    public func encode(to encoder: any Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(text, forKey: .text)
        try values.encodeIfPresent(why, forKey: .why)
        try values.encode(options, forKey: .options)
        if !effects.isEmpty { try values.encode(effects, forKey: .effects) }
    }

    /// Merapikan kiriman agent: tanpa teks kosong, tanpa pilihan dobel, tanpa akibat yang hanya
    /// mengulang pilihannya, dan tidak melebihi batas.
    public static func cleaned(_ questions: [AgentQuestion]) -> [AgentQuestion] {
        let clean = questions.compactMap { question -> AgentQuestion? in
            let text = trimmed(question.text)
            guard !text.isEmpty else { return nil }
            var seen = Set<String>()
            let options = question.options.map(trimmed).filter { !$0.isEmpty && seen.insert($0).inserted }.prefix(maxOptions)
            let sent = Dictionary(question.effects.map { (trimmed($0.key), $0.value) }, uniquingKeysWith: { first, _ in first })
            var effects: [String: [String]] = [:]
            for option in options {
                var known: Set = [option.lowercased()]
                let kept = (sent[option] ?? []).map(trimmed).filter { !$0.isEmpty && known.insert($0.lowercased()).inserted }
                if !kept.isEmpty { effects[option] = Array(kept.prefix(maxEffects)) }
            }
            let why = question.why.map(trimmed)
            return AgentQuestion(text, why: why?.isEmpty == false ? why : nil, options: Array(options), effects: effects)
        }
        return Array(clean.prefix(maxQuestions))
    }
}

/// Satu jawaban per pertanyaan: pilihan agent atau teks pemilik.
public enum QuestionAnswer: Hashable, Sendable {
    case option(String)
    case own(String)

    /// Teks yang dikirim; kosong berarti belum dijawab.
    public var value: String {
        switch self {
        case .option(let text), .own(let text): trimmed(text)
        }
    }
}

/// Satu pesan berisi pertanyaan yang dijawab beserta jawabannya, atau `nil` kalau belum ada jawaban.
/// `answers` memakai urutan pertanyaannya sebagai kunci.
public func questionReply(_ questions: [AgentQuestion], answers: [Int: QuestionAnswer]) -> String? {
    let parts = questions.enumerated().compactMap { index, question -> String? in
        guard let answer = answers[index]?.value, !answer.isEmpty else { return nil }
        return "\(question.text)\n\(answer)"
    }
    return parts.isEmpty ? nil : parts.joined(separator: "\n\n")
}

private func trimmed(_ text: String) -> String {
    text.trimmingCharacters(in: .whitespacesAndNewlines)
}
