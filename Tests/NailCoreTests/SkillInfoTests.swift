import Foundation
import Testing
@testable import NailCore

@Test func everyBuiltInStageHasASkill() {
    for stage in Workflow.builtIns.flatMap(\.stages) where !stage.skill.isEmpty {
        let skill = SkillInfo.builtIns.first { $0.id == stage.skill }
        #expect(skill?.kinds.contains(stage.kind) == true, "\(stage.skill) untuk \(stage.kind)")
    }
}

@Test(arguments: [("keamanan", StageKind.check), ("performa", .check), ("riset", .document)])
func insertableStagesHaveASkill(id: String, kind: StageKind) {
    #expect(SkillInfo.builtIns.first { $0.id == id }?.kinds.contains(kind) == true)
}

@Test func skillsAreUniqueAndDescribed() {
    let skills = SkillInfo.builtIns
    #expect(Set(skills.map { $0.id.lowercased() }).count == skills.count)
    #expect(skills.allSatisfy { !$0.id.isEmpty && !$0.name.isEmpty && !$0.summary.isEmpty && !$0.kinds.isEmpty })
}

@Test func customSkillCanBeBuilt() {
    let skill = SkillInfo(id: "x", name: "", summary: "", kinds: [])
    #expect(skill.id == "x" && skill.kinds.isEmpty)
}

/// Setiap tahap yang bisa dijalankan di project nyata memiliki skill yang sudah ditulis.
@Test func everyStageHasAWrittenSkill() throws {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    let library = SkillLibrary(directory: root.appendingPathComponent("Resources/skills"))
    for id in ["brainstorm", "grill", "spec", "desain-ui", "ticket", "develop", "test", "review", "catat"] {
        let text = try #require(library.text(id), "\(id)")
        #expect(text.hasPrefix("Tujuan tahap ini") && !text.contains("description:"))
        #expect(text.count < 5000, "\(id) terlalu panjang untuk disertakan di setiap giliran")
    }
    #expect(library.text("cari-penyebab") == nil)
    #expect(library.text("../skills/spec") == nil && library.text("") == nil)
}
