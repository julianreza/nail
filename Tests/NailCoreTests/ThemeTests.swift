import Foundation
import Testing
@testable import NailCore

private let root = ":root{--utama:#0F6B4F;--di-atas-utama:#fff;--utama-teks:#0F6B4F;--latar:#F6F5F2;--permukaan:#fff;--teks:#111;--teks-pelengkap:#555;--garis:#ddd;--huruf:Roboto;--sudut:12px}"
private let styled = DesignScreen(id: "a", name: "A", html: "<style>\(root) body{background:var(--latar);color:var(--teks)}</style><p>x</p>")
private let plain = DesignScreen(id: "b", name: "B", html: "<p style='color:#111'>x</p>")

private func designed(folder: String? = "/tidak/ada", screens: [DesignScreen] = [styled]) -> Job {
    var job = Job(project: "a", title: "a", request: "a", workflow: Workflow.builtIns[0], folder: folder)
    _ = job.apply(.start)
    _ = job.apply(.conversationAccepted(stageID: "brainstorm", draft: "b"))
    _ = job.apply(.conversationAccepted(stageID: "grill", draft: "g"))
    _ = job.apply(.documentReady(stageID: "spec", text: "s"))
    _ = job.apply(.approved(stageID: "spec"))
    _ = job.apply(.designReady(stageID: Stage.designID, text: "## Layar\n\nSatu.", screens: screens))
    return job
}

@Test func onlyScreensWithEveryVariableFit() {
    #expect(DesignTheme.fits(styled) && !DesignTheme.fits(plain))
    #expect(!DesignTheme.fits(DesignScreen(id: "c", name: "C", html: styled.html.replacingOccurrences(of: "--garis:#ddd;", with: ""))))
    #expect(DesignTheme(primary: 0x2563EB).css(for: plain).isEmpty)
    #expect(DesignTheme.original.css(for: styled).isEmpty)
}

@Test func onlyChosenPartsAreReplaced() {
    let css = DesignTheme(corners: .sharp).css(for: styled)
    #expect(css == ":root{--sudut:2px!important}")
    let color = DesignTheme(primary: 0xF2B81F).css(for: styled)
    #expect(color.contains("--utama:#F2B81F") && color.contains("--di-atas-utama:#000000") && !color.contains("--latar"))
}

@Test func everyThemeStaysReadable() {
    // Warna sulit: kuning, abu tengah, hitam, dan putih, di semua latar.
    let primaries: [UInt32] = [0xF2B81F, 0x777777, 0x000000, 0xFFFFFF, 0xFF0000, 0x2563EB, 0xB4472A, 0x0F6B4F]
    for primary in primaries {
        #expect(DesignTheme.contrast(DesignTheme.ink(on: primary), primary) >= 4.5)
        for backdrop in DesignTheme.Backdrop.allCases {
            let c = DesignTheme.colors(backdrop)
            let text = DesignTheme.readable(primary, on: [c.page, c.surface])
            for ground in [c.page, c.surface] {
                #expect(DesignTheme.contrast(text, ground) >= 4.5)
                #expect(DesignTheme.contrast(c.text, ground) >= 4.5 && DesignTheme.contrast(c.secondary, ground) >= 4.5)
            }
        }
    }
}

@Test func themeIsWrittenOnceAndCanBeUndone() {
    var job = designed()
    let before = job.documents[Stage.designID]
    _ = job.apply(.themeChanged(DesignTheme(primary: 0x2563EB)))
    _ = job.apply(.themeChanged(DesignTheme(primary: 0xB4472A, corners: .round)))
    let text = job.documents[Stage.designID] ?? ""
    #expect(text.components(separatedBy: "## Tema").count == 2 && text.contains("#B4472A") && !text.contains("#2563EB"))
    #expect(job.stageStatus[Stage.designID] == .waitingOwner)
    #expect(job.designs[Stage.designID] == [styled])
    _ = job.apply(.themeChanged(.original))
    #expect(job.documents[Stage.designID] == before && job.theme == nil)
}

@Test func themeAfterApprovalAsksToReviewThePlan() {
    var job = designed()
    _ = job.apply(.approved(stageID: Stage.designID))
    #expect(!job.canRestyle) // Ticket sedang dikerjakan.
    _ = job.apply(.ticketsProposed([Ticket(id: "T01", title: "x")], specPoints: []))
    #expect(job.isPlanSaved && job.canRestyle)
    _ = job.apply(.themeChanged(DesignTheme(backdrop: .dark)))
    #expect(job.stageStatus["ticket"] == .needsReview && job.stageStatus[Stage.designID] == .done)
    _ = job.apply(.reviewConfirmed(stageID: "ticket"))
    #expect(job.isPlanSaved)
}

@Test func demoThemeIsLockedAfterApproval() {
    var job = designed(folder: nil)
    #expect(job.canRestyle)
    _ = job.apply(.approved(stageID: Stage.designID))
    _ = job.apply(.ticketsProposed([Ticket(id: "T01", title: "x")], specPoints: []))
    #expect(!job.canRestyle)
}

private final class Seen: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: [AgentRequest] = []
    var all: [AgentRequest] { lock.withLock { stored } }
    func add(_ request: AgentRequest) { lock.withLock { stored.append(request) } }
}

@MainActor @Test func oldDesignIsPreparedOnceAndKeepsTheTheme() async throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("nail-tema-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    var job = designed(folder: folder.path, screens: [plain])
    _ = job.apply(.approved(stageID: Stage.designID))
    _ = job.apply(.ticketsProposed([Ticket(id: "T01", title: "x")], specPoints: []))
    let seen = Seen()
    let runner = JobRunner(job: job, adapters: [.claude: FakeAdapter { request in
        seen.add(request)
        return seen.all.count == 1 ? [.init(event: .failed(.interrupted))]
            : [.init(event: .finished(.design("## Layar", screens: [styled])))]
    }], slots: AgentSlots(), operations: FakeOperations())

    runner.prepareTheme()
    #expect(runner.job.stageStatus[Stage.designID] == .running && runner.job.stageStatus["ticket"] == .needsReview)
    await runner.waitUntilIdle()
    // Gagal: permintaannya tidak hilang dan ikut saat diulang.
    runner.send(.stageRerun(stageID: Stage.designID))
    await runner.waitUntilIdle()
    #expect(seen.all.count == 2 && seen.all[1].message?.contains("Semua layar") == true)
    #expect(runner.unsentComments(stageID: Stage.designID) == 0)
    #expect(runner.job.stageStatus[Stage.designID] == .waitingOwner)

    let theme = DesignTheme(primary: 0x2563EB, backdrop: .dark)
    runner.setTheme(theme)
    #expect(try String(contentsOf: folder.appendingPathComponent("docs/ai/a/04-desain-ui.md"), encoding: .utf8).contains("#2563EB"))
    let saved = try JSONDecoder().decode(SavedJob.self, from: JSONEncoder().encode(runner.saved))
    #expect(saved.job.theme == theme)

    // Revisi memakai nilai asli, dan temanya diterapkan lagi ke hasilnya.
    runner.requestRestyle("Tombol lebih besar")
    await runner.waitUntilIdle()
    #expect(seen.all[2].documents[Stage.designID]?.contains("## Tema") == false)
    #expect(runner.job.theme == theme && runner.job.documents[Stage.designID]?.contains("#2563EB") == true)
}

@Test func demoScreensFit() {
    #expect((DemoDesign.screens(revised: true) + DemoDesign.screens(revised: false)).allSatisfy(DesignTheme.fits))
}

@Test func oldSavedJobsHaveNoTheme() throws {
    var object = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(designed())) as? [String: Any])
    object["theme"] = nil
    let job = try JSONDecoder().decode(Job.self, from: JSONSerialization.data(withJSONObject: object))
    #expect(job.theme == nil)
}

private let old = DesignScreen(id: "a", name: "A", html: """
    <html><head><style>*{margin:0}body{font-family:Roboto,sans-serif;background:#F6F5F2;color:#1F2421}
    .card{background:#fff;border:1px solid #E3E0DA;border-radius:12px}.sub{color:#5C635F}.key{border:1px solid #C9C5BD;border-radius:8px;background:#fff}
    .pay{background:#0F6B4F;color:#fff;border-radius:12px}.link{color:#0F6B4F}.on{background:#1F2421;color:#fff}.row{background:#E3F1EB}
    .paid{background:#FFF4D6;color:#6E4400;border-radius:999px}.sold{background:#EFEDE9}.change{background:#E3F1EB}.change b{color:#0B5A42}.ready{background:#E3F1EB;color:#0B5A42}.err{color:#B3261E}.del{background:#B3261E;color:#fff}
    @media (max-width:9px){.card{border:0}}</style></head>
    <body><p class="sub" style="color:#5C635F">Harga: #fff; aman</p><svg><path fill="#1F2421"/></svg></body></html>
    """)

@Test func oldDesignsAreConvertedByUse() throws {
    let html = try #require(DesignConversion.convert([old])?.first).html
    func has(_ text: String) -> Bool { html.contains(text) }
    #expect(has(".card{background:var(--permukaan);border:1px solid var(--garis);border-radius:var(--sudut)}"))
    #expect(has(".pay{background:var(--utama);color:var(--di-atas-utama);border-radius:var(--sudut)}"))
    #expect(has(".link{color:var(--utama-teks)}") && has(".on{background:var(--teks);color:var(--permukaan)}"))
    #expect(has(".sub{color:var(--teks-pelengkap)}") && has("style=\"color:var(--teks-pelengkap)\""))
    #expect(has(".row{background:color-mix(in srgb,var(--utama) ") && has("border-radius:calc(var(--sudut)*0.667)"))
    // Abu-abu tetap netral, dan hijau tua di atas hijau muda ikut warna utama.
    #expect(has(".sold{background:color-mix(in srgb,var(--teks) ") && has(".change b{color:color-mix(in srgb,var(--teks) "))
    #expect(has(".ready{background:#E3F1EB;color:#0B5A42}") && has("outline:12px solid #fff"))
    // Pasangan warna status tetap, teks status yang berdiri sendiri bisa disesuaikan.
    #expect(has(".paid{background:#FFF4D6;color:#6E4400;border-radius:999px}") && has(".del{background:#B3261E;color:#fff}"))
    #expect(has(".err{color:var(--status-1)}") && has("--status-1:#B3261E"))
    // Teks dan gambar tidak disentuh.
    #expect(has(">Harga: #fff; aman</p><svg><path fill=\"#1F2421\"/></svg></body></html>") && has("@media (max-width:9px){.card{border:0}}"))
}

@Test func statusTextIsReadableOnDark() throws {
    let screen = try #require(DesignConversion.convert([old])?.first)
    #expect(!DesignTheme(primary: 0x2563EB).css(for: screen).contains("--status-"))
    let css = DesignTheme(backdrop: .dark).css(for: screen)
    let start = try #require(css.range(of: "--status-1:"))
    let color = try #require(DesignTheme.color(String(css[start.upperBound...].prefix(7))))
    #expect(DesignTheme.contrast(color, 0x22252A) >= 4.5 && DesignTheme.contrast(0xB3261E, 0x22252A) < 4.5)
}

@Test func unreadableDesignsAreLeftAlone() {
    #expect(DesignTheme.prepared([plain]) == [plain])
    #expect(DesignTheme.prepared([old, plain]) == [old, plain])
    #expect(DesignTheme.prepared([]).isEmpty)
}

@MainActor @Test func savedDesignsArePreparedWhenReopened() throws {
    let runner = JobRunner(job: designed(screens: [old]), adapters: [:], slots: AgentSlots(), operations: FakeOperations())
    #expect(runner.job.designs[Stage.designID]?.allSatisfy(DesignTheme.fits) == true)
    var object = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(runner.saved)) as? [String: Any])
    var job = try #require(object["job"] as? [String: Any])
    job["designs"] = [Stage.designID: [["id": "a", "name": "A", "html": old.html, "isWide": true]]]
    object["job"] = job
    let saved = try JSONDecoder().decode(SavedJob.self, from: JSONSerialization.data(withJSONObject: object))
    let again = JobRunner(saved: saved, adapters: [:], slots: AgentSlots(), operations: FakeOperations())
    #expect(again.job.designs[Stage.designID]?.allSatisfy(DesignTheme.fits) == true)
}

@MainActor @Test func themeChosenUpFrontReachesAgentAndDesign() {
    let theme = DesignTheme(primary: 0xB4472A, backdrop: .cream)
    var job = Job(project: "a", title: "a", request: "Kasir", workflow: Workflow.builtIns[0], folder: "/tidak/ada", theme: theme)
    #expect(job.briefing.hasPrefix("Kasir\n") && job.briefing.contains("#B4472A") && job.briefing.contains("krem"))
    #expect(!job.briefing.contains("Huruf") && job.request == "Kasir")
    _ = job.apply(.start)
    _ = job.apply(.conversationAccepted(stageID: "brainstorm", draft: "b"))
    _ = job.apply(.conversationAccepted(stageID: "grill", draft: "g"))
    _ = job.apply(.documentReady(stageID: "spec", text: "s"))
    _ = job.apply(.approved(stageID: "spec"))
    _ = job.apply(.designReady(stageID: Stage.designID, text: "Satu.", screens: [styled]))
    #expect(job.documents[Stage.designID]?.contains("`--utama`: #B4472A") == true)
    // Setelah desainnya ada, tema bisa berubah tanpa agent, jadi tidak dikirim lagi.
    #expect(job.briefing == "Kasir")
}

@Test func themeIsIgnoredWithoutChoiceOrDesignStage() {
    var workflow = Workflow.builtIns[0]
    #expect(Job(project: "a", title: "a", request: "a", workflow: workflow, theme: .original).theme == nil)
    workflow.stages.removeAll { $0.id == Stage.designID }
    let job = Job(project: "a", title: "a", request: "a", workflow: workflow, theme: DesignTheme(backdrop: .dark))
    #expect(job.theme == nil && job.briefing == "a")
}
