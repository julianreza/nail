import Foundation
import Testing
@testable import NailCore

// MARK: - Alat tes

private func stage(_ kind: StageKind, _ id: String = "spec", model: String? = nil, inputs: [String] = []) -> Stage {
    Stage(id: id, name: "Tahap", kind: kind, model: model, skill: id, inputs: inputs)
}

private func request(_ stage: Stage, documents: [String: String] = [:], sessionID: String? = nil, message: String? = nil,
                     designs: [String: [DesignScreen]] = [:], plan: [Ticket] = []) -> AgentRequest {
    AgentRequest(jobID: UUID(), stage: stage, request: "Catat penjualan toko", documents: documents,
                 designs: designs, sessionID: sessionID, message: message, plan: plan)
}

private func events(_ kind: StageKind, _ lines: [String], id: String = "spec", session: String? = nil) -> [AgentEvent] {
    var reader = ClaudeReader(stage: stage(kind, id), session: session)
    return lines.flatMap { reader.read(Data($0.utf8)) }
}

private func failure(_ events: [AgentEvent]) -> AgentFailure? {
    if case .failed(let failure)? = events.last { failure } else { nil }
}

private func value(after flag: String, in arguments: [String]) -> String? {
    arguments.firstIndex(of: flag).map { arguments[$0 + 1] }
}

/// Program pengganti `claude`: skrip shell di folder sementara.
private struct FakeClaude {
    let folder: URL
    let executable: URL

    init(_ script: String) throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("nail-claude-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        executable = folder.appendingPathComponent("claude")
        try Data("#!/bin/sh\n\(script)\n".utf8).write(to: executable)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: executable.path)
    }

    var adapter: ClaudeAdapter { ClaudeAdapter(directory: folder, executable: executable) }
    func text(_ name: String) -> String? { try? String(contentsOf: folder.appendingPathComponent(name), encoding: .utf8) }
    func remove() { try? FileManager.default.removeItem(at: folder) }
}

private func collect(_ stream: AsyncStream<AgentEvent>) async -> [AgentEvent] {
    var all: [AgentEvent] = []
    for await event in stream { all.append(event) }
    return all
}

// MARK: - Perintah

@Test func claudeRunsReadOnlyAndApartFromPersonalSettings() {
    let arguments = ClaudeCommand.arguments(for: request(stage(.document)), newSession: "baru")
    for flag in ["-p", "--safe-mode", "--strict-mcp-config", "--no-session-persistence"] { #expect(arguments.contains(flag)) }
    #expect(value(after: "--tools", in: arguments) == "Read,Glob,Grep,WebSearch")
    #expect(value(after: "--permission-prompts", in: arguments) == "none")
    #expect(value(after: "--disallowedTools", in: arguments)?.contains(".env") == true)
    #expect(!arguments.contains("--model"))
    #expect(!arguments.contains { $0.contains("dangerously") || $0 == "--bare" })
    // Permintaan pemilik tidak boleh terlihat di daftar proses.
    #expect(!arguments.contains { $0.contains("Catat penjualan") })
}

@Test func claudeKeepsOneSessionPerConversation() {
    let first = ClaudeCommand.arguments(for: request(stage(.conversation, model: "haiku")), newSession: "baru")
    #expect(value(after: "--session-id", in: first) == "baru")
    #expect(value(after: "--model", in: first) == "haiku")
    #expect(!first.contains("--no-session-persistence"))
    let next = ClaudeCommand.arguments(for: request(stage(.conversation), sessionID: "lama", message: "Ya"), newSession: "baru")
    #expect(value(after: "--resume", in: next) == "lama")
    #expect(!next.contains("--session-id"))
}

@Test func everyFrontStageHasAValidSchema() throws {
    for stage in [stage(.conversation), stage(.document), stage(.document, Stage.designID), stage(.ticketSplit)] {
        let schema = try #require(ClaudeCommand.schema(for: stage))
        #expect(try JSONSerialization.jsonObject(with: Data(schema.utf8)) is [String: Any])
    }
    #expect(ClaudeCommand.schema(for: stage(.tryOut)) == nil)
}

@Test func promptCarriesOnlyWhatTheStageReads() {
    let text = ClaudeCommand.prompt(
        for: request(stage(.document, inputs: ["grill"]), documents: ["grill": "Hanya admin", "brainstorm": "Rahasia lain"]),
        rules: "Pakai rupiah", skill: "Tulis spec")
    for part in ["Catat penjualan toko", "Hanya admin", "Pakai rupiah", "Tulis spec"] { #expect(text.contains(part)) }
    #expect(!text.contains("Rahasia lain"))
}

@Test func resumedConversationSendsOnlyTheMessage() {
    let text = ClaudeCommand.prompt(for: request(stage(.conversation), sessionID: "lama", message: "Kasir"), rules: "R", skill: "S")
    #expect(text == "Kasir")
}

@Test func revisionCarriesTheCurrentResult() {
    let document = ClaudeCommand.prompt(for: request(stage(.document), documents: ["spec": "Isi lama"], message: "Ubah S1"), rules: nil, skill: nil)
    #expect(document.contains("Isi lama") && document.contains("Ubah S1"))
    let design = ClaudeCommand.prompt(for: request(
        stage(.document, Stage.designID), message: "Besarkan", designs: [Stage.designID: [DesignScreen(id: "bayar", name: "Bayar", html: "<p>Lama</p>")]]),
                                       rules: nil, skill: nil)
    #expect(design.contains("<p>Lama</p>") && design.contains("bayar"))
    let plan = ClaudeCommand.prompt(for: request(stage(.ticketSplit), message: "Gabung", plan: [Ticket(id: "T07", title: "Struk")]), rules: nil, skill: nil)
    #expect(plan.contains("T07") && plan.contains("Struk"))
}

/// Percakapan yang dilanjutkan tidak menerima petunjuk baru, jadi aturannya harus ikut di schema.
@Test func conversationSchemaExplainsEffects() throws {
    let schema = try #require(ClaudeCommand.schema(for: stage(.conversation)))
    #expect(schema.contains(#""why":{"type":"string","description":"#))
    #expect(schema.contains(#""effects":{"type":"array","maxItems":2,"description":"#))
}

// MARK: - Keluaran

@Test func conversationResultArrivesWithQuestionsAndSession() {
    let all = events(.conversation, [
        #"{"type":"system","subtype":"init","session_id":"s1"}"#,
        "bukan json",
        #"{"type":"assistant","message":{"content":[{"type":"text","text":"Jawaban biasa"},{"type":"tool_use","name":"Read","input":{"file_path":"/a/b/Kasir.swift"}}]}}"#,
        ##"{"type":"result","subtype":"success","is_error":false,"structured_output":{"reply":"Halo","draft":"# Ide","questions":[{"text":"Siapa?","why":"Menentukan layar","options":[{"text":"Saya","effects":["Tanpa login"]}]}]}}"##,
    ], session: "s1")
    #expect(all.count == 3)
    guard all.count == 3, case .activity(let line) = all[0], case .session(let id) = all[1],
          case .finished(.conversation(let reply, let draft, let questions)) = all[2] else { Issue.record("urutan salah"); return }
    #expect(line == "Membaca Kasir.swift")
    #expect(id == "s1")
    #expect(reply == "Halo" && draft == "# Ide" && questions == [
        AgentQuestion("Siapa?", why: "Menentukan layar", options: ["Saya"], effects: ["Saya": ["Tanpa login"]])])
}

@Test func ticketsKeepTheirFields() {
    let all = events(.ticketSplit, [#"{"type":"result","subtype":"success","is_error":false,"structured_output":{"specPoints":["S1"],"tickets":[{"id":"T01","title":"Bayar","body":"b","doneWhen":["x"],"covers":["S1"],"dependsOn":[],"isScreen":true}]}}"#])
    guard case .finished(.tickets(let tickets, let points))? = all.last else { Issue.record("bukan ticket"); return }
    #expect(tickets == [Ticket(id: "T01", title: "Bayar", body: "b", doneWhen: ["x"], covers: ["S1"], isScreen: true)])
    #expect(points == ["S1"])
}

@Test func designBringsItsScreens() {
    let all = events(.document, [#"{"type":"result","subtype":"success","is_error":false,"structured_output":{"text":"Catatan","screens":[{"id":"bayar","name":"Bayar","html":"<p>x</p>","isWide":false}]}}"#], id: Stage.designID)
    guard case .finished(.design(let text, let screens))? = all.last else { Issue.record("bukan desain"); return }
    #expect(text == "Catatan" && screens == [DesignScreen(id: "bayar", name: "Bayar", html: "<p>x</p>")])
}

/// Claude Code menandai galat dengan `is_error`; `subtype`-nya tetap "success".
@Test func claudeErrorsBecomeFailures() {
    func result(_ text: String) -> String { #"{"type":"result","subtype":"success","is_error":true,"result":"\#(text)"}"# }
    func assistant(_ code: String) -> String { #"{"type":"assistant","error":"\#(code)","message":{"content":[]}}"# }
    #expect(failure(events(.document, [assistant("authentication_failed"), result("Not logged in")])) == .notLoggedIn)
    #expect(failure(events(.document, [assistant("rate_limit"), result("limit")])) == .quotaExceeded)
    #expect(failure(events(.document, [#"{"type":"rate_limit_event","rate_limit_info":{"status":"rejected"}}"#, result("limit")])) == .quotaExceeded)
    #expect(failure(events(.document, [#"{"type":"rate_limit_event","rate_limit_info":{"status":"allowed"}}"#, result("Model salah")])) == .other("Model salah"))
    let lost = #"{"type":"result","subtype":"error_during_execution","is_error":true,"errors":["No conversation"],"startup_failure_reason":"resume_target_not_found"}"#
    #expect(failure(events(.conversation, [lost], session: "s1")) == .sessionLost)
    // Sesi yang gagal tidak dicatat, supaya giliran berikutnya tidak melanjutkan sesi yang tidak ada.
    let failed = events(.conversation, [result("x")], session: "s1")
    #expect(!failed.contains { if case .session = $0 { true } else { false } })
}

@Test func incompleteResultIsAFailure() {
    #expect(failure(events(.document, [#"{"type":"result","subtype":"success","is_error":false,"structured_output":{"salah":1}}"#])) != nil)
    #expect(failure(events(.document, [#"{"type":"result","subtype":"success","is_error":false}"#])) != nil)
    let blank = #"{"type":"result","subtype":"success","is_error":false,"structured_output":{"text":"  "}}"#
    #expect(failure(events(.document, [blank])) != nil)
}

// MARK: - Proses

@Test func adapterSendsThePromptThroughStdinInTheProjectFolder() async throws {
    let fake = try FakeClaude(#"""
    cat > prompt.txt; pwd > folder.txt; echo "key=$ANTHROPIC_API_KEY" > env.txt
    printf '{"type":"result","subtype":"success","is_error":false,"structured_output":{"text":"Rp 5.000 \342\200'
    sleep 0.1
    printf '\224 lunas"}}\n'
    """#)
    defer { fake.remove() }
    let all = await collect(fake.adapter.run(request(stage(.document))))
    guard case .finished(.document(let text))? = all.last else { Issue.record("tidak selesai: \(all)"); return }
    #expect(text == "Rp 5.000 \u{2014} lunas")
    #expect(fake.text("prompt.txt")?.contains("Catat penjualan toko") == true)
    #expect(fake.text("folder.txt")?.contains(fake.folder.lastPathComponent) == true)
    #expect(fake.text("env.txt") == "key=\n")
}

@Test func deadProcessReportsItsLastError() async throws {
    let fake = try FakeClaude("echo 'error: unknown option' >&2; exit 1")
    defer { fake.remove() }
    #expect(failure(await collect(fake.adapter.run(request(stage(.document))))) == .other("error: unknown option"))
    let silent = try FakeClaude("exit 1")
    defer { silent.remove() }
    #expect(failure(await collect(silent.adapter.run(request(stage(.document))))) == .interrupted)
}

@Test func missingClaudeAndCodeStagesFailWithoutAProcess() async throws {
    let nowhere = ClaudeAdapter(directory: FileManager.default.temporaryDirectory, executable: nil)
    #expect(failure(await collect(nowhere.run(request(stage(.document))))) == .notInstalled)
    let gone = ClaudeAdapter(directory: URL(fileURLWithPath: "/tidak/ada/kasir"), executable: URL(fileURLWithPath: "/bin/sh"))
    #expect(failure(await collect(gone.run(request(stage(.document))))) == .other("Folder kasir tidak ditemukan."))
    let fake = try FakeClaude("touch jalan.txt")
    defer { fake.remove() }
    #expect(failure(await collect(fake.adapter.run(request(stage(.work))))) != nil)
    #expect(fake.text("jalan.txt") == nil)
}

/// Argumen tahap depan tidak ikut berubah karena adanya ticket.
@Test func frontStagesKeepTheirArguments() throws {
    let document = stage(.document)
    #expect(ClaudeCommand.arguments(for: request(document), newSession: "baru") == [
        "-p", "--output-format", "stream-json", "--verbose", "--safe-mode", "--strict-mcp-config",
        "--tools", "Read,Glob,Grep,WebSearch", "--allowedTools", "WebSearch", "--disallowedTools", "Read(**/.env),Read(**/.env.*)",
        "--permission-prompts", "none", "--json-schema", try #require(ClaudeCommand.schema(for: document)), "--no-session-persistence",
    ])
}

@Test func cancellingStopsTheProcess() async throws {
    let fake = try FakeClaude("echo $$ > pid.txt; exec sleep 30")
    defer { fake.remove() }
    let reader = Task { await collect(fake.adapter.run(request(stage(.document)))) }
    var pid: Int32?
    for _ in 0..<1500 where pid == nil {
        try await Task.sleep(for: .milliseconds(10))
        pid = fake.text("pid.txt").flatMap { Int32($0.trimmingCharacters(in: .whitespacesAndNewlines)) }
    }
    let running = try #require(pid)
    reader.cancel()
    var alive = true
    for _ in 0..<200 where alive {
        try await Task.sleep(for: .milliseconds(10))
        alive = kill(running, 0) == 0
    }
    #expect(!alive)
}

@Test func healthReadsVersionAndLogin() async throws {
    let fake = try FakeClaude(#"if [ "$1" = "--version" ]; then echo "2.1.348 (Claude Code)"; else echo '{"loggedIn": true}'; fi"#)
    defer { fake.remove() }
    #expect(await fake.adapter.health() == AgentHealth(installed: true, version: "2.1.348", loggedIn: true))
    #expect(await ClaudeAdapter(directory: fake.folder, executable: nil).health() == AgentHealth(installed: false, loggedIn: false))
}

/// Saat app ditutup tidak ada giliran lagi untuk Task lain, jadi prosesnya harus berhenti seketika.
@MainActor @Test func quittingStopsClaudeWithoutWaiting() async throws {
    let fake = try FakeClaude("echo $$ > pid.txt; exec sleep 30")
    defer { fake.remove() }
    let runner = JobRunner(job: Job(project: "a", title: "a", request: "a", workflow: Workflow.builtIns[3], folder: fake.folder.path),
                           adapters: [.claude: fake.adapter], slots: AgentSlots(), operations: FakeOperations())
    runner.send(.start)
    var pid: Int32?
    for _ in 0..<1500 where pid == nil {
        try await Task.sleep(for: .milliseconds(10))
        pid = fake.text("pid.txt").flatMap { Int32($0.trimmingCharacters(in: .whitespacesAndNewlines)) }
    }
    let running = try #require(pid)
    runner.stopAll()
    var alive = true
    for _ in 0..<500 where alive {
        usleep(10_000) // Sengaja memblokir main actor, seperti app yang sedang ditutup.
        alive = kill(running, 0) == 0
    }
    #expect(!alive)
}
