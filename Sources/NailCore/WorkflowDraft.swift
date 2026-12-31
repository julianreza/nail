import Foundation

/// Perubahan alur yang belum disimpan. Susunan yang tidak sah boleh ada di sini, tetapi tidak bisa disimpan.
public struct WorkflowDraft: Sendable {
    public private(set) var workflow: Workflow

    public init(_ workflow: Workflow) { self.workflow = workflow }

    public var issues: [WorkflowIssue] { workflow.validate() }
    public var canSave: Bool { issues.isEmpty }

    public mutating func rename(_ name: String, purpose: String) {
        workflow.name = name
        workflow.purpose = purpose
    }

    /// Menyisipkan tahap yang membaca semua dokumen sebelumnya. Mengembalikan id tahap baru.
    @discardableResult
    public mutating func insert(kind: StageKind, name: String, skill: String, at index: Int) -> String {
        let position = min(max(index, 0), workflow.stages.count)
        let documents = workflow.stages[..<position].filter { $0.kind == .conversation || $0.kind == .document }
        let stage = Stage(
            id: uniqueID(for: name), name: name, kind: kind, skill: skill, inputs: documents.map(\.id),
            needsApproval: [.document, .ticketSplit, .tryOut].contains(kind), canRunCommands: kind == .work,
            roleID: kind == .tryOut ? nil : Role.defaultID(forSkill: skill))
        workflow.stages.insert(stage, at: position)
        return stage.id
    }

    public mutating func remove(_ stageID: String) {
        workflow.stages.removeAll { $0.id == stageID }
        for index in workflow.stages.indices {
            workflow.stages[index].inputs.removeAll { $0 == stageID }
        }
    }

    public mutating func move(_ stageID: String, to index: Int) {
        guard let from = workflow.stages.firstIndex(where: { $0.id == stageID }) else { return }
        let stage = workflow.stages.remove(at: from)
        workflow.stages.insert(stage, at: min(max(index, 0), workflow.stages.count))
    }

    public mutating func update(_ stageID: String, _ change: (inout Stage) -> Void) {
        guard let index = workflow.stages.firstIndex(where: { $0.id == stageID }) else { return }
        change(&workflow.stages[index])
        workflow.stages[index].id = stageID
    }

    public static func duplicate(_ workflow: Workflow) -> Workflow {
        var copy = workflow
        copy.id = "\(workflow.id)-\(UUID().uuidString.prefix(8).lowercased())"
        copy.name += " (salinan)"
        return copy
    }

    private func uniqueID(for name: String) -> String {
        let words = name.lowercased().split { !$0.isLetter && !$0.isNumber }
        let base = words.isEmpty ? "tahap" : words.joined(separator: "-")
        let taken = Set(workflow.stages.map(\.id))
        guard taken.contains(base) else { return base }
        var number = 2
        while taken.contains("\(base)-\(number)") { number += 1 }
        return "\(base)-\(number)"
    }
}
