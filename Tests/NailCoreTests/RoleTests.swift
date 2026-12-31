import Foundation
import Testing
@testable import NailCore

@Test func builtInWorkflowsAreFullyStaffed() {
    for workflow in Workflow.builtIns {
        for stage in workflow.stages {
            #expect((stage.roleID == nil) == (stage.kind == .tryOut))
            #expect(stage.role == nil)
        }
    }
    #expect(Workflow.builtIns[0].stages.map(\.roleID)
        == ["pm", "pm", "pm", "desainer", "tech-lead", "developer", "qa", "tech-lead", nil, "pm"])
}

@Test func namesMustBeFilledUniqueAndNotTheOwners() {
    let team = Role.builtIns
    #expect(Role.nameIssue("QA", for: "qa", in: team) == nil)
    #expect(Role.nameIssue(" qa ", for: "pm", in: team) == "Sudah ada peran bernama QA.")
    #expect(Role.nameIssue("  ", for: "pm", in: team) == "Nama peran harus diisi.")
    #expect(Role.nameIssue("anda", for: "pm", in: team) == "Nama Anda dipakai untuk pemilik.")
}

@Test func jobsKeepTheirOwnCopy() {
    var team = Role.builtIns
    let job = Workflow.builtIns[2].staffed(by: team)
    team[4].way = "Baru"
    #expect(job.stage("test")?.role?.way == Role.builtIns[4].way)
    // Diubah lewat "Ubah alur pekerjaan": hanya tahap yang ganti peran memakai isi terbaru.
    var edited = job
    edited.stages[2].roleID = "qa"
    let saved = edited.staffed(by: team, keeping: job)
    #expect(saved.stage("test")?.role?.way == Role.builtIns[4].way)
    #expect(saved.stage("review")?.role?.way == "Baru")
}

@Test func missingRoleMeansNoRole() {
    let job = Workflow.builtIns[2].staffed(by: Role.builtIns.filter { $0.id != "qa" })
    #expect(job.stage("test")?.role == nil && job.stage("test")?.worker == "Claude")
    #expect(Workflow.builtIns[2].staffed(by: Role.builtIns).stage("test")?.worker == "QA")
}

@Test func stageModelBeatsRoleModelAndOnlyClaudeGetsIt() {
    var stage = Stage(id: "test", name: "Test", kind: .check, skill: "test")
    #expect(stage.usedModel == nil)
    stage.role = Role.builtIns[4]
    stage.role?.model = "opus"
    #expect(stage.usedModel == "opus")
    stage.model = "haiku"
    #expect(stage.usedModel == "haiku")
    stage.model = nil
    stage.agent = .codex
    #expect(stage.usedModel == nil)
}

@Test func oldStagesWithoutRolesStillDecode() throws {
    let old = #"{"id":"test","name":"Test","kind":"check","agent":"claude","skill":"test","inputs":[],"needsApproval":false,"canRunCommands":true,"isOptional":false}"#
    let stage = try JSONDecoder().decode(Stage.self, from: Data(old.utf8))
    #expect(stage.roleID == nil && stage.role == nil && stage.worker == "Claude")
}

@Test func firstFillTouchesOnlyEmptyRoles() {
    var workflow = Workflow.builtIns[0]
    workflow.stages[0].roleID = nil
    workflow.stages[1].roleID = "qa"
    workflow.stages[5].model = "haiku"
    workflow.stages[5].roleID = nil
    let filled = workflow.withDefaultRoles()
    #expect(filled.stages[0].roleID == "pm" && filled.stages[1].roleID == "qa")
    #expect(filled.stages[5].model == "haiku" && filled.stages[5].roleID == "developer")
    #expect(filled.stage("coba")?.roleID == nil)
}

@Test func newRolesGetAFreeNameAndTheirOwnID() {
    let first = Role.new(in: Role.builtIns)
    let second = Role.new(in: Role.builtIns + [first])
    #expect(first.name == "Peran baru" && second.name == "Peran baru 2")
    #expect(first.id != second.id && first.way.isEmpty && first.model == nil)
}

@Test func insertedStageGetsTheRoleOfItsSkill() {
    var draft = WorkflowDraft(Workflow.builtIns[2])
    let id = draft.insert(kind: .check, name: "Cek", skill: "keamanan", at: 1)
    #expect(draft.workflow.stage(id)?.roleID == "tech-lead")
    let mine = draft.insert(kind: .tryOut, name: "Coba", skill: "", at: 4)
    #expect(draft.workflow.stage(mine)?.roleID == nil)
}
