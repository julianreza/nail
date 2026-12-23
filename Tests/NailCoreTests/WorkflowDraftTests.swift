import Testing
@testable import NailCore

@Test func insertsCustomStage() {
    var d = WorkflowDraft(Workflow.builtIns[0])
    let id = d.insert(kind: .check, name: "Cek keamanan", skill: "keamanan", at: 8)
    #expect(d.workflow.stages[8].id == id && d.canSave)
    let second = d.insert(kind: .check, name: "Cek keamanan", skill: "keamanan", at: 9)
    #expect(second != id && d.canSave)
}

@Test func insertedStageReadsEarlierDocuments() {
    var d = WorkflowDraft(Workflow.builtIns[0])
    let id = d.insert(kind: .document, name: "Riset", skill: "riset", at: 2)
    #expect(d.workflow.stage(id)?.inputs == ["brainstorm", "grill"])
}

@Test func outOfRangeInsertIsClamped() {
    var d = WorkflowDraft(Workflow.builtIns[3])
    let id = d.insert(kind: .document, name: "Riset", skill: "riset", at: 99)
    #expect(d.workflow.stages.last?.id == id)
}

@Test func removingAStageCleansInputs() {
    var d = WorkflowDraft(Workflow.builtIns[0])
    d.remove("brainstorm")
    #expect(!d.workflow.stages.contains { $0.id == "brainstorm" || $0.inputs.contains("brainstorm") })
}

@Test func movingReviewBeforeDevelopBlocksSave() {
    var d = WorkflowDraft(Workflow.builtIns[2])
    d.move("review", to: 0)
    #expect(d.issues == [.checkWithoutWork("review")] && !d.canSave)
}

@Test func updateCannotChangeTheID() {
    var d = WorkflowDraft(Workflow.builtIns[2])
    d.update("test") { $0.name = "Uji"; $0.id = "lain" }
    #expect(d.workflow.stage("test")?.name == "Uji")
}

@Test func duplicateGetsNewIdentity() {
    let copy = WorkflowDraft.duplicate(Workflow.builtIns[0])
    #expect(copy.id != "fitur-baru" && copy.name == "Fitur baru (salinan)" && copy.stages == Workflow.builtIns[0].stages)
}

@Test(arguments: [
    ("Tombol login error waktu diklik", "perbaiki-bug"),
    ("Ganti teks judul halaman", "perubahan-kecil"),
    ("Saya punya ide app kasir", "matangkan-ide"),
    ("Tambah laporan penjualan bulanan", "fitur-baru"),
    ("Tambah video identitas toko", "fitur-baru"),
]) func suggests(request: String, id: String) {
    let s = suggestWorkflow(for: request, from: Workflow.builtIns)
    #expect(s?.workflowID == id && s?.reason.isEmpty == false)
}

@Test func blankRequestHasNoSuggestion() {
    #expect(suggestWorkflow(for: "  ", from: Workflow.builtIns) == nil)
}

@Test func fallsBackWhenTheMatchWasDeleted() {
    #expect(suggestWorkflow(for: "ada bug", from: [Workflow.builtIns[2]])?.workflowID == "perubahan-kecil")
    #expect(suggestWorkflow(for: "ada bug", from: []) == nil)
}
