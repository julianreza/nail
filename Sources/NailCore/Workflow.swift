import Foundation

public enum AgentID: String, Codable, CaseIterable, Sendable {
    case claude, codex, hermes
    /// Google Stitch, hanya untuk tahap yang menggambar layar.
    case stitch

    /// Agent yang boleh dipilih untuk sebuah tahap.
    public static func choices(forStage id: String) -> [AgentID] {
        id == Stage.designID ? allCases : general
    }

    /// Agent yang bisa mengerjakan tahap apa pun.
    public static let general: [AgentID] = [.claude, .codex, .hermes]
}

/// Jenis menentukan perilaku dan izin sebuah tahap; sisanya bebas diatur pemilik.
public enum StageKind: String, Codable, CaseIterable, Sendable {
    case conversation, document, ticketSplit, work, check, tryOut

    public var isPerTicket: Bool { self == .work || self == .check }
}

public struct Stage: Identifiable, Codable, Hashable, Sendable {
    /// Tahap yang hasilnya layar, bukan hanya teks.
    public static let designID = "desain-ui"

    public var id: String
    public var name: String
    public var kind: StageKind
    public var agent: AgentID
    public var model: String?
    /// Id skill. Hanya tahap Coba yang boleh kosong, karena tidak memakai agent.
    public var skill: String
    /// Id tahap yang dokumennya dibaca tahap ini.
    public var inputs: [String]
    public var needsApproval: Bool
    public var canRunCommands: Bool
    public var isOptional: Bool
    /// Peran yang memegang tahap ini. Id yang tidak ada di tim berarti tanpa peran.
    public var roleID: String?
    /// Salinan isi perannya, hanya terisi di pekerjaan.
    public var role: Role?

    public init(
        id: String, name: String, kind: StageKind, agent: AgentID = .claude, model: String? = nil,
        skill: String, inputs: [String] = [], needsApproval: Bool = false,
        canRunCommands: Bool = false, isOptional: Bool = false, roleID: String? = nil
    ) {
        self.id = id
        self.name = name
        self.kind = kind
        self.agent = agent
        self.model = model
        self.skill = skill
        self.inputs = inputs
        self.needsApproval = needsApproval
        self.canRunCommands = canRunCommands
        self.isOptional = isOptional
        self.roleID = roleID
    }
}

public struct Workflow: Identifiable, Codable, Hashable, Sendable {
    public var id: String
    public var name: String
    public var purpose: String
    public var stages: [Stage]

    public init(id: String, name: String, purpose: String, stages: [Stage]) {
        self.id = id
        self.name = name
        self.purpose = purpose
        self.stages = stages
    }

    public func stage(_ id: String) -> Stage? { stages.first { $0.id == id } }

    public static let builtIns: [Workflow] = [
        Workflow(
            id: "fitur-baru", name: "Fitur baru", purpose: "Dari ide sampai fitur yang siap digabung",
            stages: [
                .brainstorm, .grill, .spec,
                Stage(id: "desain-ui", name: "Desain UI", kind: .document, skill: "desain-ui",
                      inputs: ["spec"], needsApproval: true, isOptional: true),
                Stage(id: "ticket", name: "Ticket", kind: .ticketSplit, skill: "ticket",
                      inputs: ["spec", "desain-ui"], needsApproval: true),
                .develop(reading: ["spec", "desain-ui"]), .test(reading: ["spec"]),
                .review(reading: ["spec", "desain-ui"]), .tryOut,
                .notes(reading: ["brainstorm", "grill", "spec", "desain-ui"]),
            ]),
        Workflow(
            id: "perbaiki-bug", name: "Perbaiki bug", purpose: "Cari penyebabnya dulu, baru perbaiki",
            stages: [
                Stage(id: "cari-penyebab", name: "Cari penyebab", kind: .document, skill: "cari-penyebab",
                      needsApproval: true, canRunCommands: true),
                .develop(reading: ["cari-penyebab"]), .test(reading: ["cari-penyebab"]),
                .review(reading: ["cari-penyebab"]), .tryOut, .notes(reading: ["cari-penyebab"]),
            ]),
        Workflow(
            id: "perubahan-kecil", name: "Perubahan kecil", purpose: "Langsung dikerjakan, tetap dites dan direview",
            stages: [.develop(reading: []), .test(reading: []), .review(reading: [])]),
        Workflow(
            id: "matangkan-ide", name: "Matangkan ide", purpose: "Menajamkan ide menjadi spec, tanpa kode",
            stages: [.brainstorm, .grill, .spec]),
    ].map { $0.withDefaultRoles() }
}

private extension Stage {
    static let brainstorm = Stage(id: "brainstorm", name: "Brainstorm", kind: .conversation, skill: "brainstorm")
    static let grill = Stage(id: "grill", name: "Grill me", kind: .conversation, skill: "grill", inputs: ["brainstorm"])
    static let spec = Stage(id: "spec", name: "Spec", kind: .document, skill: "spec",
                            inputs: ["brainstorm", "grill"], needsApproval: true)
    static let tryOut = Stage(id: "coba", name: "Coba", kind: .tryOut, skill: "", needsApproval: true)

    static func develop(reading inputs: [String]) -> Stage {
        Stage(id: "develop", name: "Develop", kind: .work, skill: "develop", inputs: inputs, canRunCommands: true)
    }
    static func test(reading inputs: [String]) -> Stage {
        Stage(id: "test", name: "Test", kind: .check, skill: "test", inputs: inputs, canRunCommands: true)
    }
    static func review(reading inputs: [String]) -> Stage {
        Stage(id: "review", name: "Review", kind: .check, skill: "review", inputs: inputs)
    }
    static func notes(reading inputs: [String]) -> Stage {
        Stage(id: "catat", name: "Catat", kind: .document, skill: "catat", inputs: inputs,
              needsApproval: true, isOptional: true)
    }
}

extension Workflow {
    /// Alur yang sama dengan tahap Desain UI dikerjakan agent lain.
    public func designed(by agent: AgentID) -> Workflow {
        var copy = self
        for index in copy.stages.indices where copy.stages[index].id == Stage.designID {
            copy.stages[index].agent = agent
        }
        return copy
    }
}
