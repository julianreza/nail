import Foundation

/// Satu pertanyaan agent beserta pilihan jawabannya. Pilihan boleh kosong; pemilik selalu bisa menulis sendiri.
public struct AgentQuestion: Codable, Hashable, Sendable {
    public static let maxQuestions = 3
    public static let maxOptions = 4

    public let text: String
    public let options: [String]

    public init(_ text: String, options: [String]) {
        self.text = text
        self.options = options
    }

    /// Merapikan kiriman agent: tanpa teks kosong, tanpa pilihan dobel, dan tidak melebihi batas.
    public static func cleaned(_ questions: [AgentQuestion]) -> [AgentQuestion] {
        let clean = questions.compactMap { question -> AgentQuestion? in
            let text = trimmed(question.text)
            guard !text.isEmpty else { return nil }
            var seen = Set<String>()
            let options = question.options.map(trimmed).filter { !$0.isEmpty && seen.insert($0).inserted }
            return AgentQuestion(text, options: Array(options.prefix(maxOptions)))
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
