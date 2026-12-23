import Foundation

public struct WorkflowSuggestion: Equatable, Sendable {
    public let workflowID: String
    public let reason: String
}

/// Saran sederhana dari kata kunci. Pemilik selalu bisa memilih alur lain.
public func suggestWorkflow(for request: String, from workflows: [Workflow]) -> WorkflowSuggestion? {
    let words = request.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init)
    guard !words.isEmpty, let fallback = workflows.first else { return nil }

    let rules: [(id: String, keywords: Set<String>, reason: (String) -> String)] = [
        ("perbaiki-bug", ["error", "bug", "rusak", "gagal", "crash", "macet", "perbaiki"],
         { "Ada kata \"\($0)\", jadi penyebabnya dicari dulu sebelum diperbaiki." }),
        ("matangkan-ide", ["ide", "gagasan", "bingung", "konsep"],
         { "Ada kata \"\($0)\", jadi idenya ditajamkan dulu tanpa menulis kode." }),
        ("perubahan-kecil", ["ganti", "ubah", "typo", "rename", "rapikan"],
         { "Ada kata \"\($0)\" dan perubahannya tampak kecil, jadi bisa langsung dikerjakan." }),
    ]
    let available = Set(workflows.map(\.id))
    for rule in rules {
        if let word = words.first(where: rule.keywords.contains), available.contains(rule.id) {
            return WorkflowSuggestion(workflowID: rule.id, reason: rule.reason(word))
        }
    }
    if available.contains("fitur-baru") {
        return WorkflowSuggestion(
            workflowID: "fitur-baru", reason: "Ini tampak seperti hal baru, jadi dimulai dari brainstorming sampai review.")
    }
    return WorkflowSuggestion(workflowID: fallback.id, reason: "Alur yang lebih cocok tidak tersedia, jadi ini yang pertama di daftar Anda.")
}
