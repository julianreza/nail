import Foundation

public enum WorkflowIssue: Hashable, Sendable {
    case empty
    case duplicateStageID(String)
    case missingSkill(String)
    case conversationAfterWork(String)
    case documentBetweenWorkAndTryOut(String)
    case multipleTicketSplits
    case ticketSplitNotBeforeWork
    case checkWithoutWork(String)
    case multipleTryOuts
    case tryOutWithoutWork
    case tryOutBeforeTickets

    /// Tahap yang perlu ditandai di penyusun alur, kalau isunya milik satu tahap.
    public var stageID: String? {
        switch self {
        case .duplicateStageID(let id), .missingSkill(let id), .conversationAfterWork(let id),
             .documentBetweenWorkAndTryOut(let id), .checkWithoutWork(let id):
            id
        default:
            nil
        }
    }

    public var message: String {
        switch self {
        case .empty: "Alur belum memiliki tahap."
        case .duplicateStageID: "Ada dua tahap dengan id yang sama."
        case .missingSkill: "Pilih skill untuk tahap ini."
        case .conversationAfterWork: "Percakapan harus sebelum tahap yang mengubah kode."
        case .documentBetweenWorkAndTryOut: "Dokumen harus sebelum tahap yang mengubah kode, atau setelah Coba."
        case .multipleTicketSplits: "Alur hanya boleh memiliki satu tahap Pecah ticket."
        case .ticketSplitNotBeforeWork: "Pecah ticket harus tepat sebelum tahap Kerja pertama."
        case .checkWithoutWork: "Tahap Cek harus didahului tahap Kerja."
        case .multipleTryOuts: "Alur hanya boleh memiliki satu tahap Coba."
        case .tryOutWithoutWork: "Coba memerlukan tahap Kerja sebelumnya."
        case .tryOutBeforeTickets: "Coba harus setelah semua tahap Kerja dan Cek."
        }
    }
}

extension Workflow {
    public func validate() -> [WorkflowIssue] {
        guard !stages.isEmpty else { return [.empty] }
        var issues: [WorkflowIssue] = []

        var seen = Set<String>()
        for stage in stages where !seen.insert(stage.id).inserted {
            issues.append(.duplicateStageID(stage.id))
        }
        for stage in stages where stage.kind != .tryOut && stage.skill.trimmingCharacters(in: .whitespaces).isEmpty {
            issues.append(.missingSkill(stage.id))
        }

        let firstPerTicket = stages.firstIndex { $0.kind.isPerTicket } ?? stages.count
        let lastPerTicket = stages.lastIndex { $0.kind.isPerTicket }
        let firstWork = stages.firstIndex { $0.kind == .work }
        let tryOuts = stages.indices.filter { stages[$0].kind == .tryOut }
        let splits = stages.indices.filter { stages[$0].kind == .ticketSplit }

        for (index, stage) in stages.enumerated() where index > firstPerTicket {
            if stage.kind == .conversation { issues.append(.conversationAfterWork(stage.id)) }
            if stage.kind == .document, tryOuts.first.map({ index < $0 }) ?? true {
                issues.append(.documentBetweenWorkAndTryOut(stage.id))
            }
        }
        for (index, stage) in stages.enumerated() where stage.kind == .check {
            if firstWork.map({ $0 > index }) ?? true { issues.append(.checkWithoutWork(stage.id)) }
        }
        if splits.count > 1 { issues.append(.multipleTicketSplits) }
        if let split = splits.last, firstWork != split + 1 { issues.append(.ticketSplitNotBeforeWork) }

        if tryOuts.count > 1 { issues.append(.multipleTryOuts) }
        if let tryOut = tryOuts.first {
            if firstWork == nil {
                issues.append(.tryOutWithoutWork)
            } else if let lastPerTicket, tryOut < lastPerTicket {
                issues.append(.tryOutBeforeTickets)
            }
        }
        return issues
    }
}
