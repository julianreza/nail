import Foundation
import Testing
@testable import NailCore

/// Bagian NailCore yang dipakai layar Develop.
@Suite struct DevelopScreenTests {
    @Test func diffKeepsOnlyWhatTheOwnerReads() {
        let diff = DiffText("""
        diff --git a/a.txt b/a.txt
        index 1..2 100644
        --- a/a.txt
        +++ b/a.txt
        @@ -1,3 +1,3 @@
         satu
        --- bukan kepala
        +@@ bukan batas
        +++ juga isi
        @@ -9 +9 @@ fungsi
        -x
        \\ No newline at end of file
        """)
        #expect(diff.lines == [.init(kind: .same, text: "satu"), .init(kind: .removed, text: "-- bukan kepala"),
                               .init(kind: .added, text: "@@ bukan batas"), .init(kind: .added, text: "++ juga isi"),
                               .init(kind: .gap, text: ""), .init(kind: .removed, text: "x")])
        #expect(diff.summary == "2 baris baru, 2 dihapus" && !diff.isCut)
        let long = DiffText("@@ -0,0 +1,2500 @@\n" + String(repeating: "+x\n", count: 2500))
        #expect(long.lines.count == 2000 && long.added == 2500 && long.isCut)
        #expect(DiffText("Binary files a/x and b/x differ\n").lines.isEmpty)
    }

    @Test func sharedFoldersAreTooWide() {
        let home = FileManager.default.homeDirectoryForCurrentUser
        #expect(ProjectFolder.isTooWide(home) && ProjectFolder.isTooWide(home.appendingPathComponent("Documents")))
        #expect(ProjectFolder.isTooWide(URL(fileURLWithPath: "/")))
        #expect(!ProjectFolder.isTooWide(home.appendingPathComponent("Documents/kasir")))
        #expect(!ProjectFolder.isTooWide(home.appendingPathComponent("kasir")))
    }

    /// Pekerjaan yang dipindah menulis dokumennya di folder baru, dan tidak melanjutkan sesi Claude milik folder lama.
    @MainActor @Test func movingAJobCopiesItsDocuments() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("nail-pindah-\(UUID().uuidString)")
        let old = root.appendingPathComponent("lama"), new = root.appendingPathComponent("baru")
        for folder in [old, new] { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }
        defer { try? FileManager.default.removeItem(at: root) }
        var job = Job(project: "lama", title: "Kasir", request: "x", workflow: Workflow.builtIns[0], folder: old.path)
        _ = job.apply(.start)
        _ = job.apply(.conversationAccepted(stageID: "brainstorm", draft: "# Ide"))
        let runner = JobRunner(job: job, adapters: [:], slots: AgentSlots(), operations: FakeOperations())
        runner.syncFiles()
        let path = "docs/ai/kasir/01-brainstorm.md"
        let before = try Data(contentsOf: old.appendingPathComponent(path))

        let moved = JobRunner(saved: runner.saved.moved(to: ProjectFolder(name: "baru", path: new.path)), adapters: [:],
                              slots: AgentSlots(), operations: FakeOperations())
        moved.syncFiles()
        #expect(moved.id == runner.id && moved.job.project == "baru" && moved.job.folder == new.path)
        #expect(moved.sessions.isEmpty && moved.conflicts.isEmpty)
        #expect(try Data(contentsOf: new.appendingPathComponent(path)) == before)
        #expect(try Data(contentsOf: old.appendingPathComponent(path)) == before)
    }
}
