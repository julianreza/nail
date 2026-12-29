import Foundation
import Testing
@testable import NailCore

@Suite struct ClaudePermissionTests {
    private static let develop = Stage(id: "develop", name: "Develop", kind: .work, skill: "develop", canRunCommands: true)
    private static let test = Stage(id: "test", name: "Test", kind: .check, skill: "test", canRunCommands: true)
    private static let review = Stage(id: "review", name: "Review", kind: .check, skill: "review")
    private static let ticket = Ticket(id: "T01", title: "Layar bayar", body: "Buat layarnya", doneWhen: ["Bisa dibuka", "Total benar"], covers: ["S1"])

    /// Program pengganti `claude`, dengan worktree sendiri.
    private struct Fake {
        let root: URL
        var worktree: URL { root.appendingPathComponent("T01") }
        let adapter: ClaudeAdapter

        init(_ script: String, limit: Duration = .seconds(60)) throws {
            root = FileManager.default.temporaryDirectory.appendingPathComponent("nail-izin-\(UUID().uuidString)")
            try FileManager.default.createDirectory(at: root.appendingPathComponent("T01"), withIntermediateDirectories: true)
            let file = root.appendingPathComponent("claude")
            try Data("#!/bin/sh\n\(script)\n".utf8).write(to: file)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: file.path)
            adapter = ClaudeAdapter(directory: root, executable: file, turnLimit: limit)
        }

        func workplace(sites: [String] = [], changes: String = "", tests: [String] = []) -> Workplace {
            Workplace(limits: SandboxLimits(worktree: worktree, gitDirectory: root.appendingPathComponent("git"),
                                            cache: root.appendingPathComponent("cache"), toolFolders: [], sites: sites),
                      environment: ["PORT": "4123"], changes: changes, changedTests: tests)
        }

        func request(_ stage: Stage = develop, sites: [String] = []) -> AgentRequest {
            AgentRequest(jobID: UUID(), stage: stage, ticket: ticket, request: "Catat penjualan", workplace: workplace(sites: sites))
        }

        func text(_ name: String) -> String? { try? String(contentsOf: worktree.appendingPathComponent(name), encoding: .utf8) }
        func remove() { try? FileManager.default.removeItem(at: root) }
    }

    private static func ask(_ host: String, id: String = "r1") -> String {
        #"{"type":"control_request","request_id":"\#(id)","request":{"subtype":"can_use_tool","tool_name":"SandboxNetworkAccess","input":{"host":"\#(host)"}}}"#
    }
    private static let done = #"{"type":"result","is_error":false,"structured_output":{"summary":"Selesai"}}"#

    private func request(_ tool: String, host: String? = nil) -> ClaudePermission.Request {
        ClaudePermission.Request(id: "r1", tool: tool, input: Data(#"{"host":"a.com"}"#.utf8), host: host)
    }

    private func verdict(_ stage: Stage, _ output: String) -> AgentResult? {
        var reader = ClaudeReader(stage: stage, session: nil, criteria: ClaudeCommand.criteria(for: Self.ticket))
        let events = reader.read(Data(#"{"type":"result","is_error":false,"structured_output":\#(output)}"#.utf8))
        if case .finished(let result)? = events.last { return result }
        return nil
    }

    private func json(_ data: Data) throws -> [String: Any] {
        #expect(data.last == 10)
        return try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    // MARK: Protokol

    @Test func recordedRequestsAreUnderstood() throws {
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Fixtures/izin-claude.jsonl")
        let lines = try Data(contentsOf: file).split(separator: 10).map { Data($0) }
        let requests = lines.compactMap(ClaudePermission.parse)
        #expect(requests.map(\.tool) == ["SandboxNetworkAccess", "SandboxNetworkAccess"])
        #expect(requests.map(\.host) == ["example.com", "example.org"])
        // Jawaban yang terekam sama artinya dengan yang disusun Nail.
        let answers = try lines.compactMap { try JSONSerialization.jsonObject(with: $0) as? NSDictionary }.filter { $0["type"] as? String == "control_response" }
        #expect(answers.count == 2)
        #expect(try json(ClaudePermission.response(requests[0], allow: true, message: "")) as NSDictionary == answers[0])
        #expect(try json(ClaudePermission.response(requests[1], allow: false, message: "Ditolak pemilik.")) as NSDictionary == answers[1])
    }

    @Test func onlyNewSitesReachTheOwner() {
        #expect(ClaudePermission.reply(to: request("SandboxNetworkAccess", host: "Pub.dev"), sites: []) == .ask(.site("pub.dev")))
        #expect(ClaudePermission.reply(to: request("SandboxNetworkAccess", host: "pub.dev"), sites: ["pub.dev"]) == .allow)
        for host in ["127.0.0.1", "localhost", "*.dev", "a.com:22", ""] {
            #expect(ClaudePermission.reply(to: request("SandboxNetworkAccess", host: host), sites: []) == .deny("Di luar batas ticket ini."))
        }
        for tool in ["Write", "Read", "AlatBaru", ""] {
            #expect(ClaudePermission.reply(to: request(tool, host: "pub.dev"), sites: ["pub.dev"]) == .deny("Di luar batas ticket ini."))
        }
    }

    /// Claude bertanya untuk perulangan dan `$?`. Sandbox tetap berlaku, tetapi permintaan keluar darinya ditolak.
    @Test func sandboxedCommandsNeedNoAnswer() throws {
        func reply(_ input: String) throws -> ClaudePermission.Reply {
            let line = #"{"type":"control_request","request_id":"x","request":{"subtype":"can_use_tool","tool_name":"Bash","input":\#(input)}}"#
            return ClaudePermission.reply(to: try #require(ClaudePermission.parse(Data(line.utf8))), sites: [])
        }
        #expect(try reply(#"{"command":"for f in a; do echo $f; done"}"#) == .allow)
        #expect(try reply(#"{"command":"a","dangerouslyDisableSandbox":false}"#) == .allow)
        for value in ["true", "1", "\"ya\""] {
            guard case .deny = try reply(#"{"command":"a","dangerouslyDisableSandbox":\#(value)}"#) else { Issue.record("\(value) harusnya ditolak"); continue }
        }
    }

    @Test func unknownRequestsAreStillAnswered() throws {
        let line = Data(#"{"type":"control_request","request_id":"x","request":{"subtype":"hal_baru"}}"#.utf8)
        let request = try #require(ClaudePermission.parse(line))
        #expect(ClaudePermission.reply(to: request, sites: []) == .deny("Di luar batas ticket ini."))
        #expect(ClaudePermission.parse(Data(#"{"type":"assistant"}"#.utf8)) == nil)
    }

    // MARK: Perintah

    @Test func ticketRunsInItsWorktreeWithStrictSettings() async throws {
        let fake = try Fake(#"""
        read -r line; printf '%s' "$line" > prompt.txt; pwd > folder.txt; printf '%s' "$PORT" > port.txt
        for item in "$@"; do printf '%s\n' "$item"; done > argumen.txt
        printf '%s\n' '\#(Self.done)'
        cat > sisa.txt
        """#)
        defer { fake.remove() }
        var events: [AgentEvent] = []
        for await event in fake.adapter.run(fake.request()) { events.append(event) }
        guard case .process? = events.first, case .finished(.work(let files))? = events.last else { Issue.record("tidak selesai: \(events)"); return }
        #expect(files.isEmpty)
        #expect(events.contains { if case .text("Selesai") = $0 { true } else { false } })
        #expect(fake.text("folder.txt")?.hasSuffix("/T01\n") == true && fake.text("port.txt") == "4123")
        let prompt = try #require(fake.text("prompt.txt"))
        #expect(prompt.hasPrefix(#"{"message":{"content":"#) && prompt.contains("Bisa dibuka") && prompt.contains("Layar bayar"))
        let arguments = try #require(fake.text("argumen.txt")).split(separator: "\n").map(String.init)
        func value(_ flag: String) -> String? { arguments.firstIndex(of: flag).map { arguments[$0 + 1] } }
        #expect(value("--permission-prompt-tool") == "stdio" && value("--permission-mode") == "acceptEdits")
        #expect(value("--tools") == "Read,Glob,Grep,WebSearch,Bash,Edit,Write")
        #expect(value("--settings") == fake.workplace().limits.claudeSettings)
        for flag in ["--safe-mode", "--strict-mcp-config", "--no-session-persistence"] { #expect(arguments.contains(flag)) }
        #expect(!arguments.contains { $0.contains("dangerously") || $0.contains("bypass") || $0.contains("Bisa dibuka") })
    }

    @Test func reviewerCannotRunCommandsOrEdit() throws {
        let fake = try Fake("exit 0")
        defer { fake.remove() }
        let arguments = ClaudeCommand.arguments(for: fake.request(Self.review), newSession: "x")
        #expect(arguments[arguments.firstIndex(of: "--tools")! + 1] == "Read,Glob,Grep")
        #expect(!arguments.contains("acceptEdits") && !arguments.contains("--allowedTools"))
    }

    @Test func reviewerNeverSeesTheDevelopTalk() throws {
        let fake = try Fake("exit 0")
        defer { fake.remove() }
        var ticket = Self.ticket
        ticket.findings = ["Temuan putaran lalu"]
        func prompt(_ stage: Stage) -> String {
            ClaudeCommand.prompt(for: AgentRequest(jobID: UUID(), stage: stage, ticket: ticket, request: "Catat",
                                                   workplace: fake.workplace(changes: "+baris baru", tests: ["tests/a.test.js"])), rules: "Aturan", skill: "Skill")
        }
        let review = prompt(Self.review)
        for part in ["+baris baru", "tests/a.test.js", "1. Bisa dibuka", "Aturan", "Skill"] { #expect(review.contains(part)) }
        #expect(!review.contains("Temuan putaran lalu"))
        let develop = prompt(Self.develop)
        #expect(develop.contains("Temuan putaran lalu") && !develop.contains("+baris baru"))
    }

    @Test func everyTicketStageHasAValidSchema() throws {
        for stage in [Self.develop, Self.test, Self.review] {
            #expect(try JSONSerialization.jsonObject(with: Data(#require(ClaudeCommand.schema(for: stage)).utf8)) is [String: Any])
        }
    }

    // MARK: Hasil

    @Test func unratedCriterionFailsTheTest() {
        guard case .verdict(let passed, let report, let findings, _)? = verdict(
            Self.test, #"{"criteria":[{"number":1,"met":true,"proof":"tes"}],"findings":[]}"#) else { Issue.record("bukan penilaian"); return }
        #expect(!passed && report == "1 dari 2 kriteria terpenuhi" && findings == ["Belum dinilai: Total benar"])
        guard case .verdict(let good, _, let none, _)? = verdict(
            Self.test, #"{"criteria":[{"number":1,"met":true,"proof":""},{"number":2,"met":true,"proof":""}],"findings":[]}"#) else { Issue.record("bukan penilaian"); return }
        #expect(good && none.isEmpty)
        guard case .verdict(let bad, _, let reasons, _)? = verdict(
            Self.test, #"{"criteria":[{"number":1,"met":true,"proof":""},{"number":2,"met":false,"proof":"0, harusnya 5"}],"findings":["Tombol mati"]}"#) else { Issue.record("bukan penilaian"); return }
        #expect(!bad && reasons == ["Belum terpenuhi: Total benar (0, harusnya 5)", "Tombol mati"])
    }

    @Test func suggestionsDoNotFailTheReview() {
        guard case .verdict(let passed, _, let findings, let suggestions)? = verdict(
            Self.review, #"{"findings":[{"file":"src/a.js","line":3,"text":"Nama kurang jelas","mustFix":false}]}"#) else { Issue.record("bukan penilaian"); return }
        #expect(passed && findings.isEmpty && suggestions == ["src/a.js:3 Nama kurang jelas"])
        guard case .verdict(let failed, _, let must, _)? = verdict(
            Self.review, #"{"findings":[{"file":"","line":0,"text":"Data hilang","mustFix":true}]}"#) else { Issue.record("bukan penilaian"); return }
        #expect(!failed && must == ["Data hilang"])
    }

    /// Keluaran error bisa memuat kode dan letak file.
    @Test func ticketFailuresHideTheirOutput() async throws {
        let fake = try Fake("echo '/Users/x/rahasia.swift gagal' >&2; exit 1")
        defer { fake.remove() }
        var last: AgentEvent?
        for await event in fake.adapter.run(fake.request()) { last = event }
        guard case .failed(let failure)? = last else { Issue.record("harusnya gagal"); return }
        #expect(!failure.message(agent: .claude).contains("rahasia"))
    }

    // MARK: Izin saat berjalan

    /// Satu kartu untuk situs yang sama, dan jawabannya sampai ke semua permintaannya.
    @Test func answersReachTheRightRequest() async throws {
        let fake = try Fake(#"""
        read -r prompt
        printf '%s\n' '\#(Self.ask("pub.dev", id: "r1"))' '\#(Self.ask("pub.dev", id: "r2"))' '\#(Self.ask("boleh.dev", id: "r3"))'
        read -r a; read -r b; read -r c
        printf '%s\n' "$a" "$b" "$c" > jawaban.txt
        printf '%s\n' '\#(Self.ask("pub.dev", id: "r4"))'; read -r d; printf '%s\n' "$d" >> jawaban.txt
        printf '%s\n' '\#(Self.done)'
        """#)
        defer { fake.remove() }
        var asks: [PermissionAsk] = []
        for await event in fake.adapter.run(fake.request(sites: ["boleh.dev"])) {
            if case .permission(let id, let ask) = event {
                asks.append(ask)
                await fake.adapter.answer(permission: id, .once)
            }
        }
        #expect(asks == [.site("pub.dev")])
        let answers = fake.text("jawaban.txt") ?? ""
        for id in ["r1", "r2", "r3", "r4"] { #expect(answers.contains(#""request_id":"\#(id)""#)) }
        #expect(answers.components(separatedBy: #""behavior":"allow""#).count == 5)
    }

    @Test func turnLimitIgnoresWaitingForTheOwner() async throws {
        let script = #"""
        read -r prompt; printf '%s\n' '\#(Self.ask("pub.dev"))'; read -r jawaban; printf '%s\n' '\#(Self.done)'
        """#
        let fake = try Fake(script, limit: .seconds(5))
        defer { fake.remove() }
        var last: AgentEvent?
        for await event in fake.adapter.run(fake.request()) {
            if case .permission(let id, _) = event {
                try await Task.sleep(for: .seconds(6))
                await fake.adapter.answer(permission: id, .deny)
            }
            last = event
        }
        guard case .finished? = last else { Issue.record("harusnya selesai: \(String(describing: last))"); return }
    }

    @Test func turnStopsAtItsLimit() async throws {
        let fake = try Fake("read -r prompt; exec sleep 30", limit: .milliseconds(300))
        defer { fake.remove() }
        var last: AgentEvent?
        let start = ContinuousClock.now
        for await event in fake.adapter.run(fake.request()) { last = event }
        guard case .failed(.other(let message))? = last else { Issue.record("harusnya gagal"); return }
        #expect(message.contains("batas") && ContinuousClock.now - start < .seconds(15))
    }

    @Test func answeringAFinishedRunIsHarmless() async throws {
        let fake = try Fake("read -r prompt; printf '%s\\n' '\(Self.ask("pub.dev"))'; exit 1")
        defer { fake.remove() }
        var id: UUID?
        for await event in fake.adapter.run(fake.request()) { if case .permission(let new, _) = event { id = new } }
        await fake.adapter.answer(permission: try #require(id), .once)
        await fake.adapter.answer(permission: UUID(), .deny)
    }

    @Test func probeNoticesAChangedProtocol() async throws {
        let known = try Fake(#"read -r prompt; printf '%s\n' '\#(Self.ask("example.com"))'; read -r jawaban; printf '%s\n' '\#(Self.done)'"#)
        let changed = try Fake("read -r prompt; printf '%s\\n' '\(Self.done)'")
        defer { known.remove(); changed.remove() }
        #expect(await ClaudeProbe.check(known.adapter, in: known.root) == .known)
        #expect(await ClaudeProbe.check(changed.adapter, in: changed.root) != .known)
    }
}
