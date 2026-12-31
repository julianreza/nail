import Foundation
import Synchronization
import Testing
@testable import NailCore

/// Menjawab seperti server Stitch, dengan bentuk jawaban dari uji nyata 25 Desember 2026.
private final class StitchServer: @unchecked Sendable {
    private let lock = NSLock()
    private var calls: [(tool: String, arguments: [String: Any], key: String?)] = []
    private let fail: (status: Int, body: String)?

    init(fail: (Int, String)? = nil) { self.fail = fail.map { (status: $0.0, body: $0.1) } }

    var tools: [String] { lock.withLock { calls.map(\.tool) } }
    func argument(_ name: String, of tool: String) -> Any? {
        lock.withLock { calls.last { $0.tool == tool }?.arguments[name] }
    }
    var keys: Set<String?> { lock.withLock { Set(calls.map(\.key)) } }

    var transport: StitchClient.Transport {
        { [self] request in
            let body = try JSONSerialization.jsonObject(with: request.httpBody!) as! [String: Any]
            let params = body["params"] as! [String: Any], tool = params["name"] as! String
            lock.withLock {
                calls.append((tool, params["arguments"] as! [String: Any], request.value(forHTTPHeaderField: "X-Goog-Api-Key")))
            }
            if let fail, tool != "create_project" { return (Data(fail.body.utf8), fail.status) }
            let content = switch tool {
            case "create_project": #"{"name":"projects/7"}"#
            case "generate_screen_from_text": Self.output("a", "Kasir")
            case "edit_screens": Self.output("b", "Kasir (Revisi)")
            case "download_file": #"{"html":"<p>asli</p>"}"#
            default: "{}"
            }
            return (Data(#"{"id":1,"jsonrpc":"2.0","result":{"content":[],"structuredContent":\#(content)}}"#.utf8), 200)
        }
    }

    /// Gambar pendukung datang lebih dulu, tanpa `htmlCode`.
    private static func output(_ id: String, _ title: String) -> String {
        """
        {"projectId":"7","outputComponents":[{"design":{"screens":[
        {"name":"projects/7/screens/gambar","title":"QR","screenType":"IMAGE"},
        {"name":"projects/7/screens/\(id)","title":"\(title)","deviceType":"MOBILE","screenType":"DESIGN","htmlCode":{"name":"projects/7/files/\(id)"}}
        ]}},{"text":"Catatan \(id)"},{"suggestion":"Tambah layar"}]}
        """
    }

    func adapter(readsDocuments: Bool = true, key: String? = "rahasia") -> StitchAdapter {
        StitchAdapter(client: StitchClient(key: { key }, transport: transport), readsDocuments: readsDocuments) {
            ($0.replacingOccurrences(of: "asli", with: "lokal"), 0)
        }
    }
}

@MainActor private func stitchRunner(_ server: StitchServer, readsDocuments: Bool = true, key: String? = "rahasia") async -> JobRunner {
    let workflow = Workflow(id: "w", name: "W", purpose: "", stages: [
        Stage(id: Stage.designID, name: "Desain UI", kind: .document, agent: .stitch, skill: "desain-ui", needsApproval: true,
              roleID: "desainer"),
    ]).staffed(by: Role.builtIns)
    let runner = JobRunner(job: Job(project: "p", title: "t", request: "Layar kasir", workflow: workflow),
                           adapters: [.stitch: server.adapter(readsDocuments: readsDocuments, key: key)],
                           slots: AgentSlots(), operations: FakeOperations())
    runner.send(.start)
    await runner.waitUntilIdle()
    return runner
}

@MainActor @Test func stitchDrawsThenRevisesOnlyTheCommentedScreen() async {
    let server = StitchServer()
    let runner = await stitchRunner(server)
    #expect(runner.job.designs[Stage.designID] == [DesignScreen(id: "projects/7/screens/a", name: "Kasir", html: "<p>lokal</p>")])
    #expect(runner.job.documents[Stage.designID] == "Catatan a")
    #expect((server.argument("prompt", of: "generate_screen_from_text") as? String)?.contains("Layar kasir") == true)
    #expect((server.argument("prompt", of: "generate_screen_from_text") as? String)?.contains("Arahan desain:\nIkuti gaya") == true)

    runner.comment(on: ("body > p", "Teks: Total"), screenID: "projects/7/screens/a", text: "Perbesar", stageID: Stage.designID)
    runner.requestRevision(stageID: Stage.designID)
    await runner.waitUntilIdle()
    #expect(server.tools == ["create_project", "generate_screen_from_text", "download_file", "edit_screens", "download_file"])
    #expect(server.argument("selectedScreenIds", of: "edit_screens") as? [String] == ["a"])
    #expect((server.argument("prompt", of: "edit_screens") as? String)?.contains("- Teks: Total: Perbesar") == true)
    #expect((server.argument("prompt", of: "edit_screens") as? String)?.contains("Arahan desain") == false)
    // Id-nya baru, tetapi namanya tetap yang dikenal pemilik.
    #expect(runner.job.designs[Stage.designID]?.map(\.id) == ["projects/7/screens/b"])
    #expect(runner.job.designs[Stage.designID]?.map(\.name) == ["Kasir"])
    #expect(runner.designComments[Stage.designID]?.map(\.resolved) == [true])
    #expect(server.keys == ["rahasia"])
}

@MainActor @Test(arguments: [
    (401, #"{"result":{"isError":true,"content":[{"text":"API keys are not supported"}]}}"#, StageStatus.failed("Kunci Stitch ditolak. Periksa di Setting.")),
    (429, "", .waitingQuota),
    (200, #"{"result":{"isError":true,"content":[{"text":"Quota exceeded for today"}]}}"#, .waitingQuota),
    (200, #"{"result":{"isError":true,"content":[{"text":"Requested entity was not found."}]}}"#, .failed("Stitch menolak: Requested entity was not found.")),
    (502, "<html>", .failed("Jawaban Stitch tidak terbaca (502)")),
]) func stitchFailuresAreExplained(status: Int, body: String, expected: StageStatus) async {
    let runner = await stitchRunner(StitchServer(fail: (status, body)))
    #expect(runner.job.stageStatus[Stage.designID] == expected)
}

@MainActor @Test func missingKeyNeverReachesTheNetwork() async {
    let server = StitchServer()
    let runner = await stitchRunner(server, key: nil)
    #expect(server.tools.isEmpty)
    #expect(runner.job.stageStatus[Stage.designID] == .failed("Kunci Stitch belum diisi di Setting"))
}

/// Mengulang tahap setelah revisi gagal harus merevisi, bukan menggambar dari awal.
@MainActor @Test func retryAfterFailedRevisionStillRevises() async {
    let seen = Mutex<[Int]>([])
    let adapter = FakeAdapter { request in
        let count = request.comments.count
        let attempt = seen.withLock { $0.append(count); return $0.count }
        if attempt == 2 { return [.init(event: .failed(.interrupted))] }
        return [.init(event: .finished(.design("", screens: [DesignScreen(id: "s", name: "S", html: "\(attempt)")])))]
    }
    let workflow = Workflow(id: "w", name: "W", purpose: "", stages: [
        Stage(id: Stage.designID, name: "Desain UI", kind: .document, skill: "desain-ui", needsApproval: true)])
    let runner = JobRunner(job: Job(project: "p", title: "t", request: "r", workflow: workflow),
                           adapters: [.claude: adapter], slots: AgentSlots(), operations: FakeOperations())
    runner.send(.start)
    await runner.waitUntilIdle()
    runner.comment(on: ("p", "Teks"), screenID: "s", text: "x", stageID: Stage.designID)
    runner.requestRevision(stageID: Stage.designID)
    await runner.waitUntilIdle()
    runner.send(.stageRerun(stageID: Stage.designID))
    await runner.waitUntilIdle()
    #expect(seen.withLock { $0 } == [0, 1, 1])
    #expect(runner.designComments[Stage.designID]?.map(\.resolved) == [true])
}

@Test func onlyTheDesignStageOffersStitch() {
    #expect(AgentID.choices(forStage: Stage.designID).contains(.stitch))
    #expect(!AgentID.choices(forStage: "develop").contains(.stitch))
    let workflow = Workflow.builtIns[0].designed(by: .stitch)
    #expect(workflow.stages.filter { $0.agent == .stitch }.map(\.id) == [Stage.designID])
}
