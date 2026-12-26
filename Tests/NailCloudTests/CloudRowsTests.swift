import CryptoKit
import Foundation
import Testing
@testable import NailCloud
@testable import NailCore
@testable import NailStore

private let columns: [CloudTable: Set<String>] = [
    .projects: ["id", "name", "position"],
    .workflows: ["id", "name", "purpose", "position", "stages"],
    .jobs: ["id", "project_id", "title", "request", "workflow_name", "phase", "stages", "tickets",
            "tickets_version", "created_at"],
    .messages: ["job_id", "id", "stage_id", "position", "from_owner", "text"],
    .questions: ["job_id", "stage_id", "items"],
    .documents: ["job_id", "stage_id", "kind", "text", "version"],
    .comments: ["job_id", "id", "kind", "stage_id", "ticket_id", "section", "position", "text", "resolved"],
    .runs: ["job_id", "id", "stage_id", "stage_name", "ticket_id", "agent", "started_at", "ended_at", "outcome"],
    .attention: ["id", "job_id", "stage_id", "ticket_id", "title", "detail"],
]

private let kasir = ProjectFolder(name: "kasir", path: "/penanda-folder/kasir")
private let projectID = UUID()
private let created = Date(timeIntervalSinceReferenceDate: 700_000_000.25)
private let plan = [Ticket(id: "T01", title: "Layar", body: "Isi", doneWhen: ["Bisa dibuka"], covers: ["S1"], isScreen: true),
                    Ticket(id: "T02", title: "Data", dependsOn: ["T01"])]

private func startedJob(folder: String? = kasir.path) -> Job {
    var job = Job(project: "kasir", title: "Catat penjualan", request: "Catat penjualan toko",
                  workflow: Workflow.builtIns[0], folder: folder)
    _ = job.apply(.start)
    return job
}

private func save(_ job: Job, chats: [String: [ChatMessage]] = [:]) -> SavedJob {
    SavedJob(job: job, createdAt: created, savedAt: created, chats: chats, drafts: [:], questions: [:],
             designComments: [:], ticketComments: [], documentComments: [:], sessions: [:], records: [],
             files: DocumentFiles(), active: [])
}

/// Pekerjaan yang semua bagiannya terisi. Yang tidak boleh keluar dari Mac diberi "penanda-".
private func fullJob() throws -> SavedJob {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("nail-tes-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }

    var job = startedJob()
    _ = job.apply(.conversationAccepted(stageID: "brainstorm", draft: "# Ide"))
    _ = job.apply(.conversationAccepted(stageID: "grill", draft: "# Grill"))
    _ = job.apply(.documentReady(stageID: "spec", text: "# penanda-files"))
    var files = DocumentFiles()
    _ = try files.sync(job, in: root)
    _ = job.apply(.documentEdited(stageID: "spec", text: "# Spec"))
    _ = job.apply(.approved(stageID: "spec"))
    _ = job.apply(.designReady(stageID: "desain-ui", text: "# Desain",
                               screens: [DesignScreen(id: "bayar", name: "Bayar", html: "<p>penanda-html</p>")]))
    _ = job.apply(.approved(stageID: "desain-ui"))
    _ = job.apply(.ticketsProposed(plan, specPoints: ["S1"]))
    return SavedJob(
        job: job, createdAt: created, savedAt: created.addingTimeInterval(90),
        chats: ["brainstorm": [ChatMessage(fromOwner: true, text: "Halo"), ChatMessage(fromOwner: false, text: "Baik")]],
        drafts: ["grill": "Draf"], questions: ["grill": [AgentQuestion("Siapa?", options: ["Saya"])]],
        designComments: ["desain-ui": [DesignComment(screenID: "bayar", path: "penanda-elemen", label: "penanda-label",
                                                     text: "penanda-komentar")]],
        ticketComments: [TicketComment(ticketID: "T01", title: "Layar", text: "Gabung")],
        documentComments: ["spec": [DocComment(section: "Tujuan", text: "Perjelas", resolved: true)]],
        sessions: ["brainstorm": "penanda-sesi"],
        records: [RunRecord(jobID: job.id, stageID: "spec", stageName: "Spec", agent: .claude, start: created,
                            end: created.addingTimeInterval(1), outcome: .checkFailed),
                  RunRecord(jobID: job.id, ticketID: "T01", stageID: "ticket", stageName: "Ticket", agent: .claude,
                            start: created)],
        files: files, active: ["ticket"])
}

private func rows(_ jobs: [SavedJob], folders: [ProjectFolder] = [kasir], workflows: [Workflow] = []) -> [CloudRow] {
    cloudRows(CloudSource(state: .init(folders: folders, jobs: jobs, workflows: nil, unreadable: 0),
                          projectIDs: [kasir.path: projectID], damagedJobs: []), workflows: workflows)
}

private func json(_ value: some Encodable) throws -> String {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
    return String(decoding: try encoder.encode(value), as: UTF8.self)
}

private func sha256(_ text: String) -> String {
    SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
}

private extension [CloudRow] {
    func of(_ table: CloudTable) -> [CloudRow] { filter { $0.table == table } }
}

@Suite struct CloudRowsTests {
    @Test func privatePartsStayOnTheMac() throws {
        let saved = try fullJob()
        let all = try rows([saved], workflows: Workflow.builtIns).map { try json($0.values) }.joined()
        let disk = try json(saved)
        for secret in ["folder", "sesi", "html", "files", "komentar", "elemen", "label"] {
            #expect(disk.contains("penanda-\(secret)"))
        }
        #expect(!all.contains("penanda-"))
        for shared in ["Halo", "Siapa?", "Draf", "# Spec", "# Desain", "Gabung", "Perjelas", "Bisa dibuka"] {
            #expect(all.contains(shared))
        }
    }

    @Test func rowsUseExactlyTheirTableColumns() throws {
        var failed = startedJob()
        _ = failed.apply(.stageFailed(stageID: "brainstorm", .notLoggedIn))
        let all = try rows([fullJob(), save(failed)], workflows: Workflow.builtIns)
        #expect(Set(all.map(\.table)) == Set(CloudTable.allCases))
        for row in all {
            #expect(Set(row.values.keys) == columns[row.table])
            #expect(row.table.keyColumns.allSatisfy { row.values[$0] != nil && row.values[$0] != .null })
        }
        #expect(Set(all.map { $0.table.rawValue + $0.key }).count == all.count)
    }

    @Test func valuesFollowTheJob() throws {
        let saved = try fullJob(), id = saved.job.id.uuidString
        let all = rows([saved])
        #expect(all.of(.projects).map(\.values) == [
            ["id": .text(projectID.uuidString), "name": .text("kasir"), "position": .int(0)]])

        let job = try #require(all.of(.jobs).first)
        #expect(job.key == "[\"\(id)\"]")
        #expect(job.values["project_id"] == .text(projectID.uuidString))
        #expect(job.values["workflow_name"] == .text("Fitur baru") && job.values["phase"] == .text("active"))
        #expect(job.values["created_at"] == .text("2023-03-08T20:26:40.250Z"))
        let tickets = try json(#require(job.values["tickets"]))
        #expect(tickets == """
            [{"body":"Isi","covers":["S1"],"depends_on":[],"done_when":["Bisa dibuka"],"id":"T01","is_screen":true,\
            "message":null,"status":"queued","title":"Layar"},\
            {"body":"","covers":[],"depends_on":["T01"],"done_when":[],"id":"T02","is_screen":false,\
            "message":null,"status":"queued","title":"Data"}]
            """)
        #expect(try json(#require(job.values["stages"])).contains("""
            {"agent":"claude","id":"ticket","kind":"ticketSplit","message":null,"name":"Ticket","status":"waitingOwner"}
            """))

        #expect(all.of(.messages).map { $0.values["position"] } == [.int(0), .int(1)])
        #expect(all.of(.messages).map { $0.values["from_owner"] } == [.bool(true), .bool(false)])
        #expect(try json(#require(all.of(.questions).first?.values["items"])) == #"[{"options":["Saya"],"text":"Siapa?"}]"#)
        #expect(all.of(.documents).filter { $0.values["kind"] == .text("draft") }.map(\.key) == ["[\"\(id)\",\"grill\",\"draft\"]"])
        #expect(all.of(.documents).filter { $0.values["kind"] == .text("final") }.count == 4)

        let comments = all.of(.comments).map(\.values)
        let ticket = try #require(comments.first { $0["kind"] == .text("ticket") })
        #expect(ticket["ticket_id"] == .text("T01") && ticket["stage_id"] == .null && ticket["section"] == .text("Layar"))
        let document = try #require(comments.first { $0["kind"] == .text("document") })
        #expect(document["ticket_id"] == .null && document["stage_id"] == .text("spec"))
        #expect(document["section"] == .text("Tujuan") && document["resolved"] == .bool(true))
        #expect(comments.count == 2)

        let runs = all.of(.runs).map(\.values)
        #expect(runs[0]["ended_at"] == .text("2023-03-08T20:26:41.250Z") && runs[0]["outcome"] == .text("checkFailed"))
        #expect(runs[1]["ended_at"] == .null && runs[1]["outcome"] == .null && runs[1]["ticket_id"] == .text("T01"))
    }

    @Test func failedStageCarriesItsMessage() throws {
        var job = startedJob()
        _ = job.apply(.stageFailed(stageID: "brainstorm", .notLoggedIn))
        let stages = try json(#require(rows([save(job)]).of(.jobs).first?.values["stages"]))
        #expect(stages.contains(#""message":"Claude belum login","name":"Brainstorm","status":"failed""#))
    }

    @Test func sampleJobsAreNotUploaded() {
        let job = save(startedJob(folder: nil), chats: ["brainstorm": [ChatMessage(fromOwner: false, text: "Halo")]])
        #expect(rows([job], folders: []).isEmpty)
    }

    /// Project yang barisnya tidak dikirim tidak boleh dirujuk.
    @Test func jobWithoutListedProjectIsStillUploaded() throws {
        let job = try #require(rows([save(startedJob())], folders: []).of(.jobs).first)
        #expect(job.values["project_id"] == .null)
    }

    @Test func jobRowsNameTheirJob() throws {
        let saved = try fullJob()
        for row in rows([saved], workflows: Workflow.builtIns) {
            #expect(row.jobID == ([.projects, .workflows].contains(row.table) ? nil : saved.job.id))
        }
    }

    @Test func saveTimeDoesNotChangeHashes() throws {
        let saved = try fullJob()
        var later = saved
        later.savedAt += 60
        #expect(rows([later]).map(\.hash) == rows([saved]).map(\.hash))
        later.chats["brainstorm"]?[1].text = "Lain"
        let before = Set(rows([saved]).map(\.hash))
        #expect(rows([later]).filter { !before.contains($0.hash) }.map(\.table) == [.messages])
    }

    @Test func nulIsRemovedEverywhere() throws {
        let bad = "a\u{0}b"
        var job = startedJob()
        job.title = bad
        _ = job.apply(.conversationAccepted(stageID: "brainstorm", draft: bad))
        _ = job.apply(.stageFailed(stageID: "grill", .other(bad)))
        let saved = SavedJob(
            job: job, createdAt: created, savedAt: created, chats: ["grill": [ChatMessage(fromOwner: false, text: bad)]],
            drafts: [bad: bad], questions: ["grill": [AgentQuestion(bad, options: [bad])]], designComments: [:],
            ticketComments: [], documentComments: [:], sessions: [:], records: [], files: DocumentFiles(), active: [])
        let all = rows([saved])
        #expect(try !all.contains { try json($0.values).contains("u0000") || $0.key.contains("u0000") })
        #expect(try json(#require(all.of(.messages).first?.values["text"])) == #""ab""#)
        #expect(try json(#require(all.of(.questions).first?.values["items"])) == #"[{"options":["ab"],"text":"ab"}]"#)
        #expect(try json(#require(all.of(.jobs).first?.values["stages"])).contains(#""message":"ab""#))
        #expect(all.of(.documents).allSatisfy { $0.values["version"] == .text(sha256("ab")) })
    }

    @Test func documentVersionIsItsHash() throws {
        let documents = rows([try fullJob()]).of(.documents)
        let spec = try #require(documents.first { $0.values["stage_id"] == .text("spec") })
        #expect(spec.values["version"] == .text(sha256("# Spec")))
    }

    @Test func ticketsVersionFollowsContentNotStatus() throws {
        func version(_ job: Job) throws -> CloudValue {
            try #require(rows([save(job)]).of(.jobs).first?.values["tickets_version"])
        }
        let job = try fullJob().job
        var cancelled = job
        _ = cancelled.apply(.ticketCancelled(ticketID: "T01"))
        #expect(cancelled.tickets.map(\.status) != job.tickets.map(\.status))
        #expect(try version(cancelled) == version(job))

        var changed = plan
        changed[0].doneWhen = ["Bisa dibuka lagi"]
        var revised = job
        _ = revised.apply(.revisionRequested(stageID: "ticket"))
        _ = revised.apply(.ticketsProposed(changed, specPoints: ["S1"]))
        #expect(revised.tickets == changed)
        #expect(try version(revised) != version(job))
    }

    @Test func onlyRunnableWorkflowsAreOffered() {
        let sent = rows([], folders: [], workflows: Workflow.builtIns)
        #expect(sent.map { $0.values["id"] } == [.text("fitur-baru"), .text("matangkan-ide")])
        #expect(sent.map { $0.values["position"] } == [.int(0), .int(1)])
    }

    @MainActor @Test func attentionMatchesTheMac() throws {
        let answered = save(startedJob(), chats: ["brainstorm": [ChatMessage(fromOwner: false, text: "Apa masalahnya?")]])
        let quiet = save(startedJob())
        var failed = startedJob(), quota = startedJob(), cancelled = try fullJob()
        _ = failed.apply(.stageFailed(stageID: "brainstorm", .notLoggedIn))
        _ = quota.apply(.stageFailed(stageID: "brainstorm", .quotaExceeded))
        _ = cancelled.job.apply(.ticketCancelled(ticketID: "T01"))
        // Tanpa tahap yang sedang berjalan, supaya JobRunner tidak menandainya terhenti.
        let jobs = [answered, quiet, save(failed), save(quota), save(cancelled.job)]
        let runners = jobs.map { JobRunner(saved: $0, adapters: [:], slots: AgentSlots(), operations: FakeOperations()) }
        let expected = attention(in: runners)
        #expect(expected.count == 4)
        #expect(rows(jobs).of(.attention).map(\.values) == expected.map { item in
            ["id": .text(item.id), "job_id": .text(item.jobID.uuidString),
             "stage_id": item.stageID.map(CloudValue.text) ?? .null,
             "ticket_id": item.ticketID.map(CloudValue.text) ?? .null,
             "title": .text(item.title), "detail": .text(item.detail)]
        })
    }

    /// Kunci yang sama dua kali dalam satu kiriman ditolak Postgres.
    @Test func repeatedKeyIsSentOnce() throws {
        var job = try fullJob().job
        _ = job.apply(.revisionRequested(stageID: "ticket"))
        _ = job.apply(.ticketsProposed(plan + [Ticket(id: "T02", title: "Kembar", dependsOn: ["T01"])], specPoints: []))
        _ = job.apply(.ticketCancelled(ticketID: "T01"))
        #expect(attention(for: save(job)).count == 2)
        #expect(rows([save(job)]).of(.attention).map { $0.values["title"] } == [.text("T02 Data")])
    }
}
