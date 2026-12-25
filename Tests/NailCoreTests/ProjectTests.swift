import Foundation
import Testing
@testable import NailCore

// MARK: - Alat tes

private final class TempFolder {
    let url: URL
    init() throws {
        url = FileManager.default.temporaryDirectory.appendingPathComponent("nail-tes-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }
    deinit { try? FileManager.default.removeItem(at: url) }
    func read(_ path: String) -> String? { try? String(contentsOf: url.appendingPathComponent(path), encoding: .utf8) }
    func write(_ text: String, _ path: String) throws { try Data(text.utf8).write(to: url.appendingPathComponent(path)) }
    var files: [String] {
        (FileManager.default.enumerator(atPath: url.path)?.allObjects as? [String] ?? []).filter { $0.hasSuffix(".md") }.sorted()
    }
}

private let slug = "docs/ai/catat-penjualan"

private func realJob(_ folder: URL, workflow: Int = 0) -> Job {
    Job(project: "kasir", title: "Catat penjualan!", request: "Catat penjualan toko", workflow: Workflow.builtIns[workflow], folder: folder.path)
}

private func script(_ request: AgentRequest) -> [FakeStep] {
    switch request.stage.kind {
    case .conversation:
        [.init(event: .session("s-\(request.stage.id)")),
         .init(event: .finished(.conversation(reply: "Baik", draft: "Draf \(request.stage.id)", questions: [AgentQuestion("Siapa?", options: ["Saya"])])))]
    case .ticketSplit:
        [.init(event: .finished(.tickets([Ticket(id: "T01", title: "Layar: \"bayar\"", covers: ["S1"], isScreen: true),
                                         Ticket(id: "T02", title: "Data", dependsOn: ["T01"])], specPoints: ["S1"])))]
    default:
        [.init(event: .finished(.document("# \(request.stage.name)\n\(request.message ?? "")")))]
    }
}

private final class Requests: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: [AgentRequest] = []
    func add(_ request: AgentRequest) { lock.lock(); defer { lock.unlock() }; stored.append(request) }
    var all: [AgentRequest] { lock.lock(); defer { lock.unlock() }; return stored }
}

@MainActor private func runner(_ job: Job, script: @escaping @Sendable (AgentRequest) -> [FakeStep] = script) -> JobRunner {
    JobRunner(job: job, adapters: [.claude: FakeAdapter(script: script)], slots: AgentSlots(), operations: FakeOperations())
}

/// Menjalankan pekerjaan nyata sampai rencana ticketnya ada.
@MainActor private func planned(_ folder: URL) async -> JobRunner {
    let runner = runner(realJob(folder))
    runner.send(.start)
    await runner.waitUntilIdle()
    for id in ["brainstorm", "grill"] {
        runner.acceptConversation(stageID: id)
        await runner.waitUntilIdle()
    }
    for id in ["spec", "desain-ui"] {
        runner.send(.approved(stageID: id))
        await runner.waitUntilIdle()
    }
    return runner
}

// MARK: - Batas di rencana ticket

@MainActor @Test func realJobStopsAtTheTicketPlan() async throws {
    let folder = try TempFolder()
    let runner = await planned(folder.url)
    #expect(runner.job.isPlanSaved)
    runner.send(.approved(stageID: "ticket"))
    await runner.waitUntilIdle()
    #expect(runner.job.isPlanSaved)
    #expect(runner.job.tickets.allSatisfy { $0.status == .queued && $0.reachedStages.isEmpty })
    #expect(runner.job.phase == .active)
    #expect(attention(in: [runner]).isEmpty)
    #expect(pipeline(for: runner.job).first { $0.id == "ticket" }?.status == .done)
}

/// Alur yang langsung masuk Kerja, atau diubah di tengah jalan, tetap tidak menjalankan ticket.
@Test func realJobNeverStartsTickets() {
    let folder = URL(fileURLWithPath: "/tidak/ada")
    var direct = realJob(folder, workflow: 2)
    #expect(direct.apply(.start).isEmpty)
    #expect(direct.tickets.isEmpty)
    var edited = realJob(folder, workflow: 3)
    _ = edited.apply(.start)
    _ = edited.apply(.conversationAccepted(stageID: "brainstorm", draft: "x"))
    _ = edited.apply(.conversationAccepted(stageID: "grill", draft: "x"))
    _ = edited.apply(.documentReady(stageID: "spec", text: "x"))
    let work = Workflow.builtIns[0].stage("develop")!
    try? edited.editWorkflow(Workflow(id: "x", name: "x", purpose: "", stages: Workflow.builtIns[3].stages + [work]))
    #expect(edited.apply(.approved(stageID: "spec")).isEmpty)
    #expect(edited.tickets.isEmpty && edited.phase == .active)
}

@Test func onlyFrontWorkflowsRunInAFolder() {
    #expect(Workflow.builtIns.map { $0.folderIssue == nil } == [true, false, false, true])
    #expect(Workflow.builtIns[0].designed(by: .stitch).folderIssue == nil)
    var other = Workflow.builtIns[3]
    other.stages[0].agent = .codex
    #expect(other.folderIssue?.contains("Codex") == true)
    #expect(AgentID.choices(forStage: "spec", inFolder: true) == [.claude])
    #expect(AgentID.choices(forStage: Stage.designID, inFolder: true) == [.claude, .stitch])
}

// MARK: - Dokumen

@MainActor @Test func documentsLandInDocsAI() async throws {
    let folder = try TempFolder()
    let first = runner(realJob(folder.url))
    first.send(.start)
    await first.waitUntilIdle()
    #expect(folder.files.isEmpty)
    first.acceptConversation(stageID: "brainstorm")
    await first.waitUntilIdle()
    #expect(folder.read("\(slug)/01-brainstorm.md") == "Draf brainstorm\n")

    // Pekerjaan lain berjudul sama mendapat folder sendiri.
    let second = await planned(folder.url)
    #expect(folder.files.filter { $0.hasPrefix("\(slug)-2/") }.count == 6)
    #expect(second.files.folder == "\(slug)-2")
    let ticket = try #require(folder.read("\(slug)-2/tickets/T01-layar-bayar.md"))
    #expect(ticket.hasPrefix("---\nid: T01\ntitle: \"Layar: \\\"bayar\\\"\"\nstatus: rencana\ndepends_on: []\ncovers: [S1]\n"))
    #expect(second.conflicts.isEmpty && second.filesError == nil)
}

/// Dokumen diedit di editor lain: Nail bertanya dulu, dan tahap berikutnya membaca yang dipilih.
@MainActor @Test func outsideEditsAreNeverOverwritten() async throws {
    let folder = try TempFolder(), requests = Requests()
    let runner = runner(realJob(folder.url)) { requests.add($0); return script($0) }
    runner.send(.start)
    await runner.waitUntilIdle()
    runner.acceptConversation(stageID: "brainstorm")
    await runner.waitUntilIdle()
    try folder.write("Versi editor\n", "\(slug)/01-brainstorm.md")
    runner.acceptConversation(stageID: "grill")
    await runner.waitUntilIdle()
    #expect(runner.job.stageStatus["grill"] == .waitingOwner)
    let conflict = try #require(runner.conflicts.first)
    #expect(conflict.stageID == "brainstorm" && conflict.path == "\(slug)/01-brainstorm.md")
    #expect(folder.read(conflict.path) == "Versi editor\n")

    runner.resolve(conflict, useFile: true)
    #expect(runner.conflicts.isEmpty && runner.job.documents["brainstorm"] == "Versi editor")
    runner.acceptConversation(stageID: "grill")
    await runner.waitUntilIdle()
    #expect(requests.all.last?.documents["brainstorm"] == "Versi editor")

    try folder.write("Editan kedua", conflict.path)
    runner.syncFiles()
    runner.resolve(try #require(runner.conflicts.first), useFile: false)
    #expect(folder.read(conflict.path) == "Versi editor\n" && runner.conflicts.isEmpty)
    // File yang dihapus pemilik tidak dibuat lagi selama isinya tidak berubah.
    try FileManager.default.removeItem(at: folder.url.appendingPathComponent(conflict.path))
    runner.syncFiles()
    #expect(folder.read(conflict.path) == nil && runner.conflicts.isEmpty)
}

@MainActor @Test func editedTicketFilesCanBeKept() async throws {
    let folder = try TempFolder()
    let runner = await planned(folder.url)
    let path = "\(slug)/tickets/T02-data.md"
    try folder.write("catatan saya", path)
    runner.syncFiles()
    let conflict = try #require(runner.conflicts.first)
    #expect(conflict.stageID == nil)
    runner.resolve(conflict, useFile: true)
    #expect(runner.conflicts.isEmpty && folder.read(path) == "catatan saya")
    // Spec yang diubah menandai rencananya perlu ditinjau, dan "Sudah sesuai" kembali ke rencana tersimpan.
    try folder.write("Spec baru", "\(slug)/03-spec.md")
    runner.syncFiles()
    runner.resolve(try #require(runner.conflicts.first), useFile: true)
    #expect(runner.job.stageStatus["ticket"] == .needsReview)
    runner.send(.reviewConfirmed(stageID: "ticket"))
    #expect(runner.job.isPlanSaved)
}

@Test func droppedTicketsAreMarkedNotDeleted() throws {
    let folder = try TempFolder()
    var job = realJob(folder.url), files = DocumentFiles()
    _ = job.apply(.start)
    for id in ["brainstorm", "grill"] { _ = job.apply(.conversationAccepted(stageID: id, draft: "x")) }
    for id in ["spec", "desain-ui"] {
        _ = job.apply(.documentReady(stageID: id, text: "x"))
        _ = job.apply(.approved(stageID: id))
    }
    // Rencana yang salah bisa memiliki dua ticket dengan id yang sama.
    _ = job.apply(.ticketsProposed([Ticket(id: "T01", title: "A"), Ticket(id: "T02", title: "B"), Ticket(id: "T02", title: "C")], specPoints: []))
    #expect(try files.sync(job, in: folder.url).isEmpty)
    #expect(try files.sync(job, in: folder.url).isEmpty)
    _ = job.apply(.revisionRequested(stageID: "ticket"))
    _ = job.apply(.ticketsProposed([Ticket(id: "T01", title: "A baru")], specPoints: []))
    #expect(try files.sync(job, in: folder.url).isEmpty)
    #expect(folder.read("\(slug)/tickets/T01-a.md")?.contains("A baru") == true)
    #expect(folder.read("\(slug)/tickets/T02-b.md")?.contains("status: tidak dipakai") == true)
}

@MainActor @Test func missingProjectFolderIsReported() async throws {
    let runner = runner(realJob(URL(fileURLWithPath: "/tidak/ada/kasir")))
    runner.send(.start)
    await runner.waitUntilIdle()
    runner.acceptConversation(stageID: "brainstorm")
    #expect(runner.filesError?.contains("kasir") == true)
}

// MARK: - Penyimpanan

@MainActor @Test func jobsSurviveARestart() async throws {
    let folder = try TempFolder(), state = try TempFolder()
    let store = JobStore(directory: state.url.appendingPathComponent("Nail"))
    let before = await planned(folder.url)
    before.comment(onTicket: before.job.tickets[0], text: "Gabung")
    try store.save(before.saved)
    try store.save([ProjectFolder(name: "kasir", path: folder.url.path)])

    let loaded = store.load()
    #expect(loaded.folders.map(\.name) == ["kasir"] && loaded.unreadable == 0)
    let after = JobRunner(saved: try #require(loaded.jobs.first), adapters: [.claude: FakeAdapter(script: script)],
                          slots: AgentSlots(), operations: FakeOperations())
    #expect(after.id == before.id && after.job.isPlanSaved)
    #expect(after.job.documents == before.job.documents && after.job.tickets == before.job.tickets)
    #expect(after.chats["grill"]?.map(\.text) == before.chats["grill"]?.map(\.text))
    #expect(after.ticketComments == before.ticketComments && after.records == before.records)
    after.syncFiles()
    #expect(after.conflicts.isEmpty && after.files == before.files)
}

/// App ditutup saat agent menjawab: tahapnya bisa diulang, dengan pesan dan sesi yang sama.
@MainActor @Test func interruptedStageCanBeRepeated() async throws {
    let folder = try TempFolder(), requests = Requests()
    let slow: @Sendable (AgentRequest) -> [FakeStep] = { request in
        request.message == nil ? script(request) : [.init(delay: .seconds(30), event: .failed(.interrupted))]
    }
    let before = runner(realJob(folder.url), script: slow)
    before.send(.start)
    await before.waitUntilIdle()
    before.say("Hanya admin", stageID: "brainstorm")
    for _ in 0..<200 where before.records.count < 2 { try await Task.sleep(for: .milliseconds(5)) }
    let saved = try JSONDecoder().decode(SavedJob.self, from: JSONEncoder().encode(before.saved))
    before.stopAll()
    await before.waitUntilIdle()

    let after = JobRunner(saved: saved, adapters: [.claude: FakeAdapter { requests.add($0); return script($0) }],
                          slots: AgentSlots(), operations: FakeOperations())
    #expect(after.job.stageStatus["brainstorm"] == .failed("Agent berhenti sebelum selesai"))
    #expect(after.records.allSatisfy { $0.end != nil })
    after.send(.stageRerun(stageID: "brainstorm"))
    await after.waitUntilIdle()
    #expect(requests.all.map(\.message) == ["Hanya admin"] && requests.all.map(\.sessionID) == ["s-brainstorm"])
}

@MainActor @Test func lostSessionContinuesFromTheChat() async throws {
    let folder = try TempFolder(), requests = Requests()
    let runner = runner(realJob(folder.url)) { request in
        requests.add(request)
        return request.sessionID != nil ? [.init(event: .failed(.sessionLost))] : script(request)
    }
    runner.send(.start)
    await runner.waitUntilIdle()
    runner.say("Hanya admin", stageID: "brainstorm")
    await runner.waitUntilIdle()
    runner.send(.stageRerun(stageID: "brainstorm"))
    await runner.waitUntilIdle()
    let last = try #require(requests.all.last)
    #expect(last.sessionID == nil && runner.job.stageStatus["brainstorm"] == .waitingOwner)
    #expect(last.message?.contains("Agent: Baik") == true && last.message?.contains("Pemilik: Hanya admin") == true)
}

@Test func unreadableStateIsKeptAndReported() throws {
    let state = try TempFolder()
    let store = JobStore(directory: state.url)
    try FileManager.default.createDirectory(at: state.url.appendingPathComponent("jobs"), withIntermediateDirectories: true)
    try state.write("rusak", "jobs/x.json")
    try state.write("rusak", "projects.json")
    #expect(store.load().unreadable == 2)
    try store.save([ProjectFolder(name: "a", path: "/a")])
    #expect(state.read("jobs/x.json") == "rusak")
    #expect(state.read("projects-rusak.json") == "rusak")
    #expect(store.load().folders.map(\.name) == ["a"])
    #expect(JobStore(directory: state.url.appendingPathComponent("baru")).load().unreadable == 0)
}

// MARK: - Folder

@Test func projectNamesStayDistinct() {
    let home = FileManager.default.homeDirectoryForCurrentUser
    #expect(ProjectFolder(URL(fileURLWithPath: "/a/kasir"), taken: ["toko"]).name == "kasir")
    #expect(ProjectFolder(URL(fileURLWithPath: "/a/kasir"), taken: ["kasir"]).name == "kasir (a)")
    #expect(ProjectFolder(URL(fileURLWithPath: "/a/kasir"), taken: ["kasir", "kasir (a)"]).name == "kasir (a) 2")
    #expect(ProjectFolder.issue(with: home) != nil && ProjectFolder.issue(with: URL(fileURLWithPath: "/")) != nil)
    #expect(ProjectFolder.issue(with: home.deletingLastPathComponent()) != nil)
    #expect(ProjectFolder.issue(with: home.appendingPathComponent("kasir")) == nil)
}
