/// Satu cabang di pohon keputusan: pilihan agent, "Terserah agent", atau jawaban pemilik sendiri.
public struct DecisionBranch: Identifiable, Equatable, Sendable {
    public enum Kind: Equatable, Sendable { case option, noPreference, own }

    public static let noPreference = "Terserah agent"

    /// Mulai dari 1; juga angka yang ditekan untuk memilihnya.
    public let number: Int
    public let kind: Kind
    public let title: String
    public let effects: [String]
    public let isSuggested: Bool

    public var id: Int { number }
}

extension AgentQuestion {
    /// Pertanyaan lama dan agent yang tidak mengirim akibat tampil tanpa kolom akibat.
    public var hasEffects: Bool { !effects.isEmpty }

    /// Skill bawaan menaruh saran agent di pilihan pertama.
    public func branches(marksSuggestion: Bool) -> [DecisionBranch] {
        // Agent kadang menulis "Terserah agent" sendiri; cabangnya tetap satu.
        let choices = options.filter { $0 != DecisionBranch.noPreference }
        var branches = choices.enumerated().map { index, option in
            DecisionBranch(number: index + 1, kind: .option, title: option, effects: effects[option] ?? [],
                           isSuggested: marksSuggestion && index == 0 && choices.count > 1)
        }
        branches.append(DecisionBranch(number: branches.count + 1, kind: .noPreference, title: DecisionBranch.noPreference,
                                       effects: ["Agent memilih dan mencatat alasannya"], isSuggested: false))
        branches.append(DecisionBranch(number: branches.count + 1, kind: .own, title: "Tulis sendiri", effects: [],
                                       isSuggested: false))
        return branches
    }
}
