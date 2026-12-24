# Nail 1: Fondasi dan UI Demo Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** App Mac yang semua layar utamanya hidup dengan agent palsu, supaya pemilik bisa menilai tampilan dan alurnya tanpa memakai kuota.

**Architecture:** `NailCore` adalah Swift package tanpa UI. Isinya alur, mesin status murni (`Job.apply(event) -> [effect]`), protokol agent, dan pelaksana yang menjalankan effect lewat agent. `NailApp` adalah SwiftUI yang hanya membaca status dan mengirim event. Agent palsu memakai protokol yang sama dengan agent asli, jadi mesin ini tidak berubah saat Claude dipasang di rencana 2.

**Tech Stack:** Swift 6 (language mode 6), SwiftUI, Observation, Swift Testing, SwiftPM. Tanpa pustaka pihak ketiga.

**Spec:** `docs/superpowers/specs/2026-12-23-nail-agent-workflow-app-design.md`

**Rencana berikutnya, ditulis setelah rencana ini selesai:**
2. Tahap depan dengan Claude: `ClaudeAdapter`, penyimpanan dokumen `docs/ai/`, skill, tambah project, penyimpanan status.
3. Tahap paralel dengan Claude: worktree, izin, profil project, penggabungan, Coba, Catat.
4. Codex. 5. Hermes.

## Urutan pengerjaan

Urutan ini disetujui pemilik dan menggantikan urutan nomor task:

1. Task 1 sampai 3: selesai.
2. Task 7: komponen dan build Mac. **Berhenti 1:** pemilik menilai gayanya di Mac.
3. Task 4 sampai 6: mesin. `ProgressTracker` memakai enum statusnya sendiri karena `StageStatus` baru ada di Task 4.
4. Task 8 sampai 11: layar. **Berhenti 2:** pemilik mencoba alur lengkap.
5. Task 12, lalu Task 13.

## Global Constraints

- Target macOS 26 ke atas.
- `NailCore` tidak mengimpor SwiftUI, AppKit, atau framework UI Apple lain. Tesnya harus lulus di Linux.
- Tanpa dependency pihak ketiga. Komponen affectUI ditulis ulang di SwiftUI, bukan diimpor.
- Hanya kode MIT di `flohoeller/affectui` (commit `7d3bca6`) yang boleh jadi acuan kode. Komponen Pro boleh ditiru sebagai referensi susunan dan perilaku, tanpa mengambil kode sumbernya.
- Bahasa UI Indonesia, istilah teknis tetap bahasa Inggris (Ticket, Review, branch).
- Batas agent bersamaan: default 3, rentang 1 sampai 8. Batas ini berlaku untuk seluruh app.
- Percobaan tahap Kerja paling banyak 3, lalu "Butuh Anda". Konflik gabung diperbaiki otomatis paling banyak 1 kali.
- Tidak ada yang jalan ulang tanpa diminta pemilik.
- Agent dibedakan dengan simbol dan nama, bukan warna. Semua animasi mati kalau Reduce Motion aktif.
- Mode terang dan gelap mengikuti macOS.
- Tampilan mengikuti `docs/design/` dan token di bagian 10 spec. Kalau tabel atau teks tampilan di sebuah task berbeda, spec dan desain yang berlaku.
- Repo ini publik: data contoh, foto layar, dan log tidak boleh berisi data pribadi pemilik.
- Rencana ini tidak menjalankan CLI agent, tidak menulis ke project, dan tidak memanggil git.

## Review Focus

1. Agent berhenti tanpa hasil (crash, dimatikan): ticket harus menjadi "Butuh Anda" dengan pilihan Ulangi, bukan "berjalan" selamanya. → Task 5
2. Agent mengusulkan ticket yang saling bergantung melingkar, merujuk ticket yang tidak ada, atau ber-id ganda: persetujuan ditahan dan alasannya terlihat. → Task 3
3. Pemilik membatalkan ticket yang ditunggu ticket lain: ticket penunggu menjadi "Butuh Anda", bukan antre selamanya. → Task 4
4. Tombol Setujui ditekan dua kali, atau event datang dari proses yang sudah dibatalkan: diabaikan, tidak ada tahap yang jalan dobel. → Task 4 dan 5
5. Alur 12 tahap dengan 20 ticket dan judul panjang: layar tetap terbaca, tidak terpotong diam-diam. → Task 6 dan 8

## Struktur file

```
Package.swift
scripts/test.sh                 tes NailCore; memakai Docker kalau swift tidak ada
scripts/make-app.sh             membungkus NailApp menjadi build/Nail.app (macOS)
.github/workflows/mac.yml       build, tes, dan foto layar di runner macOS
Sources/NailCore/
  Workflow.swift                Stage, StageKind, Workflow, alur bawaan
  WorkflowValidation.swift      aturan susunan
  WorkflowDraft.swift           penyuntingan alur
  WorkflowSuggestion.swift      saran alur sederhana
  Ticket.swift                  Ticket, TicketStatus, pemeriksaan daftar ticket
  Job.swift                     status pekerjaan
  JobMachine.swift              event, effect, perpindahan
  Agent.swift                   protokol agent, event, hasil, kegagalan
  AgentSlots.swift              batas agent bersamaan
  JobRunner.swift               menjalankan effect
  Presentation.swift            data siap tampil untuk UI
  Demo/FakeAdapter.swift, Demo/DemoData.swift
Sources/NailApp/
  NailApp.swift, AppModel.swift, Theme.swift, Snapshots.swift
  Kit/   komponen acuan affectUI, satu file per komponen
  Views/ satu file per layar, disebut di task-nya
Tests/NailCoreTests/            satu file per file sumber
```

---

### Task 1: Alur dan aturan susunannya

**Files:**
- Create: `Package.swift`, `.gitignore` (`.build/`, `build/`, `.DS_Store`), `scripts/test.sh`, `Sources/NailCore/Workflow.swift`, `Sources/NailCore/WorkflowValidation.swift`
- Test: `Tests/NailCoreTests/WorkflowTests.swift`

**Interfaces — Produces:**

```swift
public enum AgentID: String, Codable, CaseIterable, Sendable { case claude, codex, hermes }
public enum StageKind: String, Codable, CaseIterable, Sendable {
    case conversation, document, ticketSplit, work, check, tryOut
    public var isPerTicket: Bool   // work, check
}
public struct Stage: Identifiable, Codable, Hashable, Sendable {
    public var id: String, name: String, kind: StageKind, agent: AgentID, model: String?
    public var skill: String            // id skill; boleh kosong hanya untuk tryOut
    public var inputs: [String]         // id tahap yang dokumennya dibaca
    public var needsApproval: Bool, canRunCommands: Bool, isOptional: Bool
}
public struct Workflow: Identifiable, Codable, Hashable, Sendable {
    public var id: String, name: String, purpose: String, stages: [Stage]
    public static let builtIns: [Workflow]   // id: "fitur-baru", "perbaiki-bug", "perubahan-kecil", "matangkan-ide"
    public func validate() -> [WorkflowIssue]
}
public enum WorkflowIssue: Hashable, Sendable {
    case empty, duplicateStageID(String), missingSkill(String), conversationAfterWork(String)
    case documentBetweenWorkAndTryOut(String), multipleTicketSplits, ticketSplitNotBeforeWork
    case checkWithoutWork(String), multipleTryOuts, tryOutWithoutWork, tryOutBeforeTickets
    public var message: String          // kalimat bahasa Indonesia untuk penyusun alur
}
```

- [ ] **Step 1: Buat package dan skrip tes**

`Package.swift`: tools-version 6.2, `.macOS(.v26)`, library `NailCore`, test target `NailCoreTests`. Target executable `NailApp` ditambahkan di dalam `#if os(macOS)` pada Task 7. `scripts/test.sh` menjalankan `swift test "$@"`, dan kalau `swift` tidak ada: `docker run --rm -v "$PWD:/w" -w /w swift:6.4 swift test "$@"`.

- [ ] **Step 2: Tulis tes yang gagal**

```swift
@Test func builtInsAreValidAndOrdered() {
    #expect(Workflow.builtIns.allSatisfy { $0.validate().isEmpty })
    let names = Dictionary(uniqueKeysWithValues: Workflow.builtIns.map { ($0.id, $0.stages.map(\.name)) })
    #expect(names["fitur-baru"] == ["Brainstorm", "Grill me", "Spec", "Desain UI", "Ticket", "Develop", "Test", "Review", "Coba", "Catat"])
    #expect(names["perbaiki-bug"] == ["Cari penyebab", "Develop", "Test", "Review", "Coba", "Catat"])
    #expect(names["perubahan-kecil"] == ["Develop", "Test", "Review"])
    #expect(names["matangkan-ide"] == ["Brainstorm", "Grill me", "Spec"])
}
@Test func stageFlagsMatchSpec() {
    let s = Dictionary(uniqueKeysWithValues: Workflow.builtIns[0].stages.map { ($0.name, $0) })
    #expect(["Spec", "Desain UI", "Ticket", "Catat"].allSatisfy { s[$0]!.needsApproval })
    #expect(s["Desain UI"]!.isOptional && s["Catat"]!.isOptional)
    #expect(s["Test"]!.canRunCommands && !s["Review"]!.canRunCommands)
}
// Helper: st("a", .work) membuat Stage dengan id dan name "a", agent claude, skill "x".
@Test(arguments: [
    ([], WorkflowIssue.empty),
    ([st("a", .work), st("a", .check)], .duplicateStageID("a")),
    ([st("a", .work), st("b", .conversation)], .conversationAfterWork("b")),
    ([st("a", .work), st("b", .document)], .documentBetweenWorkAndTryOut("b")),
    ([st("a", .ticketSplit), st("b", .ticketSplit), st("c", .work)], .multipleTicketSplits),
    ([st("a", .ticketSplit), st("b", .document), st("c", .work)], .ticketSplitNotBeforeWork),
    ([st("a", .check), st("b", .work)], .checkWithoutWork("a")),
    ([st("a", .work), st("b", .tryOut), st("c", .tryOut)], .multipleTryOuts),
    ([st("a", .document), st("b", .tryOut)], .tryOutWithoutWork),
    ([st("a", .work), st("b", .tryOut), st("c", .check)], .tryOutBeforeTickets),
] as [([Stage], WorkflowIssue)])
func rejectsInvalidOrder(stages: [Stage], issue: WorkflowIssue) {
    #expect(Workflow(id: "w", name: "w", purpose: "", stages: stages).validate().contains(issue))
}
@Test func skillRequiredExceptTryOut() {
    var a = st("a", .work); a.skill = ""
    var b = st("b", .tryOut); b.skill = ""
    #expect(Workflow(id: "w", name: "w", purpose: "", stages: [a, b]).validate() == [.missingSkill("a")])
}
```

- [ ] **Step 3: Jalankan, pastikan gagal.** Run: `scripts/test.sh` Expected: gagal kompilasi, `cannot find 'Workflow' in scope`.
- [ ] **Step 4: Implementasikan kedua file sesuai Interfaces.** Skill bawaan ber-id sama dengan id tahap (`brainstorm`, `grill`, `spec`, `desain-ui`, `ticket`, `develop`, `test`, `review`, `catat`, `cari-penyebab`). `Cari penyebab` memiliki `canRunCommands = true`.
- [ ] **Step 5: Jalankan, pastikan lulus.** Run: `scripts/test.sh` Expected: PASS.
- [ ] **Step 6: Commit** `git add Package.swift .gitignore scripts Sources Tests && git commit -m "Add workflow model and ordering rules"`

---

### Task 2: Menyunting dan menyarankan alur

**Files:**
- Create: `Sources/NailCore/WorkflowDraft.swift`, `Sources/NailCore/WorkflowSuggestion.swift`
- Test: `Tests/NailCoreTests/WorkflowDraftTests.swift`

**Interfaces:**
- Consumes: `Workflow`, `Stage`, `StageKind`, `WorkflowIssue`.
- Produces:

```swift
public struct WorkflowDraft: Sendable {
    public private(set) var workflow: Workflow
    public init(_ workflow: Workflow)
    public var issues: [WorkflowIssue] { get }
    public var canSave: Bool { get }                       // issues kosong
    @discardableResult public mutating func insert(kind: StageKind, name: String, skill: String, at index: Int) -> String  // id baru, unik
    public mutating func remove(_ stageID: String)         // juga menghapusnya dari inputs tahap lain
    public mutating func move(_ stageID: String, to index: Int)
    public mutating func update(_ stageID: String, _ change: (inout Stage) -> Void)
    public static func duplicate(_ workflow: Workflow) -> Workflow   // id baru, nama + " (salinan)"
}
public struct WorkflowSuggestion: Equatable, Sendable { public let workflowID: String; public let reason: String }
public func suggestWorkflow(for request: String, from workflows: [Workflow]) -> WorkflowSuggestion?
```

- [ ] **Step 1: Tulis tes yang gagal**

```swift
@Test func insertsCustomStage() {
    var d = WorkflowDraft(Workflow.builtIns[0])
    let id = d.insert(kind: .check, name: "Cek keamanan", skill: "keamanan", at: 8)
    #expect(d.workflow.stages[8].id == id && d.canSave)
    let second = d.insert(kind: .check, name: "Cek keamanan", skill: "keamanan", at: 9)
    #expect(second != id && d.canSave)
}
@Test func removingAStageCleansInputs() {
    var d = WorkflowDraft(Workflow.builtIns[0])
    d.remove("brainstorm")
    #expect(!d.workflow.stages.contains { $0.inputs.contains("brainstorm") })
}
@Test func movingReviewBeforeDevelopBlocksSave() {
    var d = WorkflowDraft(Workflow.builtIns[2])
    d.move("review", to: 0)
    #expect(d.issues == [.checkWithoutWork("review")] && !d.canSave)
}
@Test(arguments: [
    ("Tombol login error waktu diklik", "perbaiki-bug"), ("Ganti teks judul halaman", "perubahan-kecil"),
    ("Saya punya ide app kasir", "matangkan-ide"), ("Tambah laporan penjualan bulanan", "fitur-baru"),
]) func suggests(request: String, id: String) {
    let s = suggestWorkflow(for: request, from: Workflow.builtIns)
    #expect(s?.workflowID == id && s?.reason.isEmpty == false)
}
@Test func blankRequestHasNoSuggestion() { #expect(suggestWorkflow(for: "  ", from: Workflow.builtIns) == nil) }
```

- [ ] **Step 2: Jalankan, pastikan gagal.** Run: `scripts/test.sh --filter WorkflowDraftTests` Expected: `cannot find 'WorkflowDraft' in scope`.
- [ ] **Step 3: Implementasikan.** Saran memakai kata kunci: bug (`error`, `bug`, `rusak`, `gagal`, `crash`), kecil (`ganti`, `ubah teks`, `typo`, `rename`), ide (`ide`, `gagasan`, `bingung`) sebagai kata utuh, dan selain itu `fitur-baru`. Alasan menyebut kata yang ditemukan. Kalau alur yang cocok sudah dihapus pemilik, pakai alur pertama yang ada. Rencana 2 menggantinya dengan Claude di balik fungsi yang sama.
- [ ] **Step 4: Jalankan, pastikan lulus.** Expected: PASS.
- [ ] **Step 5: Commit** `git commit -am "Add workflow editing and suggestions"` (setelah `git add Sources Tests`)

---

### Task 3: Ticket dan pemeriksaan daftarnya

**Files:**
- Create: `Sources/NailCore/Ticket.swift`
- Test: `Tests/NailCoreTests/TicketTests.swift`

**Interfaces — Produces:**

```swift
public enum OwnerReason: Codable, Hashable, Sendable {
    case tooManyAttempts, mergeConflict, interrupted, permission(String), dependencyCancelled(String), agentError(String)
}
public enum TicketStatus: Codable, Hashable, Sendable {
    case queued, running(stageID: String), waitingQuota(stageID: String)
    case needsOwner(OwnerReason), merged, cancelled
}
public struct Ticket: Identifiable, Codable, Hashable, Sendable {
    public var id: String, title: String, body: String
    public var covers: [String], dependsOn: [String]
    public var status: TicketStatus = .queued
    public var currentStageID: String?            // tahap yang sudah dijadwalkan atau berjalan
    public var attempts: [String: Int] = [:]      // id tahap Kerja -> jumlah percobaan
    public var findings: [String] = []            // temuan terakhir untuk tahap Kerja
    public var hasRetriedConflict = false
    public init(id: String, title: String, body: String = "", covers: [String] = [], dependsOn: [String] = [])
}
public enum TicketPlanIssue: Hashable, Sendable {
    case empty, duplicateID(String), unknownDependency(ticket: String, dependency: String), cycle([String]), uncovered(String)
    public var blocksApproval: Bool               // false hanya untuk uncovered
    public var message: String
}
public func checkTicketPlan(_ tickets: [Ticket], specPoints: [String]) -> [TicketPlanIssue]
```

- [ ] **Step 1: Tulis tes yang gagal**

```swift
@Test func completePlanHasNoIssues() {
    #expect(checkTicketPlan([Ticket(id: "T01", title: "Login", covers: ["S1"]), Ticket(id: "T02", title: "Bayar", covers: ["S2"], dependsOn: ["T01"])], specPoints: ["S1", "S2"]).isEmpty)
}
@Test func uncoveredPointWarnsButDoesNotBlock() {
    let i = checkTicketPlan([Ticket(id: "T01", title: "Login", covers: ["S1"])], specPoints: ["S1", "S2"])
    #expect(i == [.uncovered("S2")] && !i[0].blocksApproval)
}
@Test func brokenPlansBlock() {
    let cyc = checkTicketPlan([Ticket(id: "T01", title: "a", dependsOn: ["T02"]), Ticket(id: "T02", title: "b", dependsOn: ["T01"])], specPoints: [])
    #expect(cyc == [.cycle(["T01", "T02"])] && cyc[0].blocksApproval)
    #expect(checkTicketPlan([Ticket(id: "T01", title: "a", dependsOn: ["T01"])], specPoints: []) == [.cycle(["T01"])])
    #expect(checkTicketPlan([Ticket(id: "T01", title: "a", dependsOn: ["T09"])], specPoints: []) == [.unknownDependency(ticket: "T01", dependency: "T09")])
    #expect(checkTicketPlan([Ticket(id: "T01", title: "a"), Ticket(id: "T01", title: "b")], specPoints: []) == [.duplicateID("T01")])
    #expect(checkTicketPlan([], specPoints: []) == [.empty])
}
```

- [ ] **Step 2: Jalankan, pastikan gagal.** Run: `scripts/test.sh --filter TicketTests`
- [ ] **Step 3: Implementasikan.** Anggota `cycle` diurutkan menurut id, satu isu per lingkaran.
- [ ] **Step 4: Jalankan, pastikan lulus.** Expected: PASS.
- [ ] **Step 5: Commit** `git commit -m "Add tickets and ticket plan checks"`

---

### Task 4: Mesin pekerjaan

**Files:**
- Create: `Sources/NailCore/Job.swift`, `Sources/NailCore/JobMachine.swift`
- Test: `Tests/NailCoreTests/JobMachineTests.swift`

**Interfaces:**
- Consumes: Task 1 dan 3.
- Produces:

```swift
public enum StageStatus: Codable, Hashable, Sendable {
    case notStarted, running, waitingOwner, done, needsReview, skipped, waitingQuota, failed(String)
}
public enum JobPhase: String, Codable, Sendable { case active, readyToMerge, merged, completed }  // completed: alur tanpa kode
public struct CombinedTests: Codable, Hashable, Sendable { public var passed: Bool; public var summary: String }
public struct Job: Identifiable, Codable, Sendable {
    public let id: UUID
    public var project: String, title: String, request: String
    public private(set) var workflow: Workflow            // salinan milik pekerjaan ini
    public private(set) var phase: JobPhase
    public private(set) var stageStatus: [String: StageStatus]   // tahap yang bukan per ticket
    public private(set) var documents: [String: String]          // id tahap -> markdown
    public private(set) var tickets: [Ticket]
    public private(set) var specPoints: [String]
    public private(set) var combinedTests: CombinedTests?
    public init(project: String, title: String, request: String, workflow: Workflow)
    public mutating func apply(_ event: JobEvent) -> [JobEffect]
    public mutating func editWorkflow(_ new: Workflow) throws(WorkflowEditError)
}
public enum JobEvent: Sendable {
    case start
    case documentReady(stageID: String, text: String)     // hasil tahap Dokumen
    case conversationAccepted(stageID: String, draft: String)   // tombol Lanjut
    case ticketsProposed([Ticket], specPoints: [String])
    case approved(stageID: String), skipped(stageID: String), documentEdited(stageID: String, text: String)
    case reviewConfirmed(stageID: String), stageRerun(stageID: String), stageFailed(stageID: String, AgentFailure)
    case ticketStarted(ticketID: String, stageID: String)
    case workFinished(ticketID: String, stageID: String)
    case checkFinished(ticketID: String, stageID: String, passed: Bool, findings: [String])
    case ticketFailed(ticketID: String, AgentFailure)
    case permissionNeeded(ticketID: String, command: String), permissionAnswered(ticketID: String)
    case ticketMerged(ticketID: String), ticketConflicted(ticketID: String)
    case ticketRetried(ticketID: String), ticketCancelled(ticketID: String)
    case combinedTestsFinished(CombinedTests)
    case tryOutFeedback(String), mergeConfirmed
    case agentChanged(stageID: String, AgentID)
}
public enum JobEffect: Equatable, Sendable {
    case runStage(stageID: String), runTicketStage(ticketID: String, stageID: String)
    case mergeTicket(ticketID: String), runCombinedTests, mergeToMain
}
public enum WorkflowEditError: Error, Equatable { case invalid([WorkflowIssue]), changesStartedStage(String) }
public enum AgentFailure: Error, Codable, Hashable, Sendable { case notInstalled, notLoggedIn, quotaExceeded, interrupted, other(String) }
```

**Aturan yang tidak terlihat dari signature:**
- `skipped` berlaku untuk tahap Percakapan, Dokumen, dan Coba yang belum mulai atau sedang aktif. `agentChanged` hanya untuk tahap yang belum mulai, gagal, atau menunggu kuota.
- `stageFailed(.quotaExceeded)` menjadi `waitingQuota`; kegagalan lain menjadi `failed(pesan)`. Keduanya hanya jalan lagi lewat `stageRerun`.
- Event yang tidak cocok dengan status saat ini diabaikan: status tetap dan hasilnya `[]`.
- `runTicketStage` diterbitkan sekali saat ticket siap; `currentStageID` diisi saat itu, status tetap `queued` sampai `ticketStarted`.
- `approved` untuk Coba berarti Puas. `approved` untuk Ticket diabaikan kalau ada isu yang `blocksApproval`.
- Tahap Percakapan berstatus `waitingOwner` begitu dimulai, dan tetap menerbitkan `runStage` untuk giliran pertama agent.
- Tanpa tahap Pecah ticket, dibuat satu ticket `T01` berjudul judul pekerjaan; badannya dokumen terakhir, atau `request` kalau tidak ada.
- `ticketRetried` mengulang tahap terakhir ticket dan mengosongkan `attempts` serta `hasRetriedConflict`.
- Ticket dari `tryOutFeedback` memakai nomor berikutnya (`T04`), judul "Perbaikan dari Coba", dan Coba kembali `notStarted`.
- Tes gabungan gagal tetap membuka Coba (atau `readyToMerge`), dengan `combinedTests.passed == false` agar UI memperingatkan.
- Setelah semua ticket `merged` atau `cancelled`, minimal satu `merged`, terbit `runCombinedTests`.

- [ ] **Step 1: Tulis tes yang gagal**

Helper di file tes: `job(_ id: String)` membuat pekerjaan dari alur bawaan; `small()` adalah `job("perubahan-kecil")` yang sudah `start`; `withSpecWaiting()` dan `atTicketStage()` memajukan `fitur-baru` sampai titik itu; `withTickets(_:)` memajukannya sampai ticket disetujui dan mengembalikan effect terakhir; `passChecks(_:_:)` mengirim event lulus sampai `mergeTicket`; `pass(_ ticket:)` memanggil `passChecks` lalu `ticketMerged` dan mengembalikan effect terakhir.

```swift
@Test func walksFrontStages() {
    var j = job("fitur-baru")
    #expect(j.apply(.start) == [.runStage(stageID: "brainstorm")])
    #expect(j.stageStatus["brainstorm"] == .waitingOwner)
    #expect(j.apply(.conversationAccepted(stageID: "brainstorm", draft: "# Ide")) == [.runStage(stageID: "grill")])
    #expect(j.apply(.conversationAccepted(stageID: "grill", draft: "# Grill")) == [.runStage(stageID: "spec")])
    #expect(j.apply(.documentReady(stageID: "spec", text: "# Spec")).isEmpty && j.stageStatus["spec"] == .waitingOwner)
    #expect(j.apply(.approved(stageID: "spec")) == [.runStage(stageID: "desain-ui")])
    #expect(j.apply(.skipped(stageID: "desain-ui")) == [.runStage(stageID: "ticket")])
}
@Test func duplicateApprovalIsIgnored() {
    var j = withSpecWaiting()
    _ = j.apply(.approved(stageID: "spec"))
    #expect(j.apply(.approved(stageID: "spec")).isEmpty)
}
@Test func brokenTicketPlanCannotBeApproved() {
    var j = atTicketStage()
    _ = j.apply(.ticketsProposed([Ticket(id: "T01", title: "a", dependsOn: ["T09"])], specPoints: []))
    #expect(j.apply(.approved(stageID: "ticket")).isEmpty && j.stageStatus["ticket"] == .waitingOwner)
}
@Test func onlyReadyTicketsStart() {
    var (j, fx) = withTickets([Ticket(id: "T01", title: "a"), Ticket(id: "T02", title: "b"), Ticket(id: "T03", title: "c", dependsOn: ["T01"])])
    #expect(fx == [.runTicketStage(ticketID: "T01", stageID: "develop"), .runTicketStage(ticketID: "T02", stageID: "develop")])
    #expect(pass("T01", &j) == [.runTicketStage(ticketID: "T03", stageID: "develop")])
}
@Test func failedCheckReturnsToWorkThenAsksOwner() {
    var j = small()
    for attempt in 1...3 {
        _ = j.apply(.ticketStarted(ticketID: "T01", stageID: "develop"))
        _ = j.apply(.workFinished(ticketID: "T01", stageID: "develop"))
        _ = j.apply(.ticketStarted(ticketID: "T01", stageID: "test"))
        let fx = j.apply(.checkFinished(ticketID: "T01", stageID: "test", passed: false, findings: ["Tombol mati"]))
        #expect(fx == (attempt < 3 ? [.runTicketStage(ticketID: "T01", stageID: "develop")] : []))
        #expect(j.tickets[0].findings == ["Tombol mati"])
    }
    #expect(j.tickets[0].status == .needsOwner(.tooManyAttempts))
}
@Test func conflictIsRetriedOnce() {
    var j = small(); passChecks("T01", &j)
    #expect(j.apply(.ticketConflicted(ticketID: "T01")) == [.runTicketStage(ticketID: "T01", stageID: "develop")])
    passChecks("T01", &j)
    #expect(j.apply(.ticketConflicted(ticketID: "T01")).isEmpty && j.tickets[0].status == .needsOwner(.mergeConflict))
}
@Test func quotaWaitsAndRestartsSameStage() {
    var j = small(); _ = j.apply(.ticketStarted(ticketID: "T01", stageID: "develop"))
    #expect(j.apply(.ticketFailed(ticketID: "T01", .quotaExceeded)).isEmpty)
    #expect(j.tickets[0].status == .waitingQuota(stageID: "develop"))
    #expect(j.apply(.ticketRetried(ticketID: "T01")) == [.runTicketStage(ticketID: "T01", stageID: "develop")])
}
@Test func cancellingADependencyAsksOwner() {
    var (j, _) = withTickets([Ticket(id: "T01", title: "a"), Ticket(id: "T02", title: "b", dependsOn: ["T01"])])
    _ = j.apply(.ticketCancelled(ticketID: "T01"))
    #expect(j.tickets[1].status == .needsOwner(.dependencyCancelled("T01")))
    #expect(j.apply(.workFinished(ticketID: "T01", stageID: "develop")).isEmpty)
    #expect(j.apply(.ticketRetried(ticketID: "T02")) == [.runTicketStage(ticketID: "T02", stageID: "develop")])
}
@Test func tryOutFeedbackLoopsThenMerges() {
    var (j, _) = withTickets([Ticket(id: "T01", title: "a")])
    #expect(pass("T01", &j) == [.runCombinedTests])
    _ = j.apply(.combinedTestsFinished(.init(passed: true, summary: "12 tes lulus")))
    #expect(j.stageStatus["coba"] == .waitingOwner)
    #expect(j.apply(.tryOutFeedback("Tombol terlalu kecil")) == [.runTicketStage(ticketID: "T02", stageID: "develop")])
    #expect(pass("T02", &j) == [.runCombinedTests])
    _ = j.apply(.combinedTestsFinished(.init(passed: true, summary: "12 tes lulus")))
    #expect(j.apply(.approved(stageID: "coba")) == [.runStage(stageID: "catat")])
    #expect(j.apply(.skipped(stageID: "catat")).isEmpty && j.phase == .readyToMerge)
    #expect(j.apply(.mergeConfirmed) == [.mergeToMain] && j.phase == .merged)
}
@Test func failedStageWaitsForRerun()               // spec stageFailed(.quotaExceeded) -> .waitingQuota, tanpa effect; stageRerun -> [.runStage(stageID: "spec")]
@Test func ideaWorkflowCompletesWithoutMerge()      // setelah spec disetujui: phase == .completed, tanpa effect
@Test func editingADocumentFlagsLaterStages()       // edit brainstorm saat spec done: grill dan spec .needsReview, effect kosong; reviewConfirmed -> .done
@Test func smallWorkflowIsReadyWithoutTryOut()      // T01 merged + tes gabungan gagal: .readyToMerge dan combinedTests.passed == false
@Test func editWorkflowKeepsStartedStages() throws {
    var j = job("fitur-baru"); _ = j.apply(.start)
    var d = WorkflowDraft(j.workflow); d.insert(kind: .document, name: "Riset", skill: "riset", at: 2)
    try j.editWorkflow(d.workflow)
    #expect(j.workflow.stages[2].name == "Riset")
    d.remove("brainstorm")
    #expect(throws: WorkflowEditError.changesStartedStage("brainstorm")) { try j.editWorkflow(d.workflow) }
}
```

Isi empat tes yang hanya disebut namanya sesuai komentarnya.

- [ ] **Step 2: Jalankan, pastikan gagal.** Run: `scripts/test.sh --filter JobMachineTests`
- [ ] **Step 3: Implementasikan `Job` dan `apply`.** Tahap per ticket dianggap sudah dimulai kalau ada ticket yang pernah mencapainya.
- [ ] **Step 4: Jalankan, pastikan lulus.** Expected: PASS untuk semua tes.
- [ ] **Step 5: Commit** `git commit -m "Add job state machine"`

---

### Task 5: Agent palsu dan pelaksana

**Files:**
- Create: `Sources/NailCore/Agent.swift`, `Sources/NailCore/AgentSlots.swift`, `Sources/NailCore/JobRunner.swift`, `Sources/NailCore/Demo/FakeAdapter.swift`, `Sources/NailCore/Demo/DemoData.swift`
- Test: `Tests/NailCoreTests/JobRunnerTests.swift`

**Interfaces:**
- Consumes: Task 1, 3, 4.
- Produces:

```swift
public struct AgentRequest: Sendable {
    public let runID: UUID; public let jobID: UUID; public let stage: Stage; public let ticket: Ticket?
    public let request: String; public let documents: [String: String]
    public let sessionID: String?; public let message: String?     // giliran percakapan berikutnya
}
public enum AgentResult: Sendable {
    case conversation(reply: String, draft: String), document(String)
    case tickets([Ticket], specPoints: [String]), work(changedFiles: [String])
    case verdict(passed: Bool, report: String, findings: [String])
}
public enum AgentEvent: Sendable {
    case session(String), text(String), activity(String)
    case permission(id: UUID, command: String), finished(AgentResult), failed(AgentFailure)
}
public enum PermissionDecision: Sendable { case once, always, deny }
public struct AgentHealth: Sendable, Equatable { public var installed: Bool, version: String?, loggedIn: Bool }
public protocol AgentAdapter: Sendable {
    var id: AgentID { get }
    func health() async -> AgentHealth
    func run(_ request: AgentRequest) -> AsyncStream<AgentEvent>   // membatalkan Task pembaca menghentikan proses
    func answer(permission id: UUID, _ decision: PermissionDecision) async
}
public actor AgentSlots { public init(limit: Int = 3); public func setLimit(_ n: Int); public func acquire() async throws; public func release() }  // FIFO, limit dijepit 1...8, acquire melempar CancellationError saat dibatalkan

public struct ChatMessage: Identifiable, Sendable { public let id: UUID; public let fromOwner: Bool; public var text: String }
public struct PendingPermission: Identifiable, Sendable { public let id: UUID; public let ticketID: String; public let command: String }
@MainActor @Observable public final class JobRunner: Identifiable {
    public private(set) var job: Job
    public private(set) var chats: [String: [ChatMessage]]        // id tahap
    public private(set) var activity: [String: [String]]          // id tahap, atau id ticket
    public private(set) var permissions: [PendingPermission]
    public private(set) var thinking: Set<String>                 // id tahap yang sedang dikerjakan agent
    public init(job: Job, adapters: [AgentID: any AgentAdapter], slots: AgentSlots, operations: any JobOperations)
    public func send(_ event: JobEvent)
    public func say(_ text: String, stageID: String)              // teks kosong diabaikan
    public func acceptConversation(stageID: String)               // memakai draf terakhir
    public func answer(_ permission: PendingPermission, _ decision: PermissionDecision)
    public func changeAgent(_ agent: AgentID, stageID: String)
    public func waitUntilIdle() async                             // untuk tes
}
public protocol JobOperations: Sendable {      // demo di sini; git asli di rencana 3
    func mergeTicket(_ ticketID: String, job: Job) async -> Bool  // false: konflik
    func runCombinedTests(job: Job) async -> CombinedTests
    func mergeToMain(job: Job) async
}
public struct FakeStep: Sendable { public var delay: Duration; public var event: AgentEvent }
public final class FakeAdapter: AgentAdapter {
    public init(id: AgentID = .claude, script: @escaping @Sendable (AgentRequest) -> [FakeStep])   // menunggu jawaban setelah langkah .permission
}
public struct FakeOperations: JobOperations { public init() }     // selalu berhasil
public enum DemoData {
    public static func script(speed: Double) -> @Sendable (AgentRequest) -> [FakeStep]   // speed 0 = tanpa jeda
    @MainActor public static func runners(speed: Double) -> [JobRunner]                  // empat pekerjaan contoh
}
```

`changeAgent` mengirim `agentChanged` dan tidak menjalankan ulang apa pun. `skipped`, `ticketCancelled`, dan `stageRerun` membatalkan run yang masih berjalan untuk tahap atau ticket itu.

- [ ] **Step 1: Tulis tes yang gagal** (semua `@MainActor`, `speed: 0`)

```swift
@Test func demoFeatureRunsToMerge()           // jalankan fitur-baru: say, acceptConversation x2, approve; akhirnya phase == .merged dan semua ticket .merged
@Test func neverExceedsLimit()                // 6 ticket bebas, slots limit 2, script menghitung run aktif: puncak == 2
@Test func streamEndingWithoutResultAsksOwner() {   // script mengembalikan [.activity("mulai")] saja
    // -> tickets[0].status == .needsOwner(.interrupted); setelah ticketRetried dan script normal, ticket lanjut
}
@Test func cancelledRunCannotChangeTheTicket() // batalkan saat berjalan, tunggu idle: status tetap .cancelled dan slot terlepas (run lain bisa mulai)
@Test func permissionPausesOnlyThatTicket()   // T01 meminta "npm publish": T01 .needsOwner(.permission("npm publish")), T02 tetap sampai .merged; answer(.once) -> T01 selesai
@Test func deniedPermissionContinuesRun()     // .deny diteruskan ke adapter; run menyelesaikan hasilnya sendiri
@Test func reviewGetsNoChatHistory()          // AgentRequest untuk tahap review: sessionID == nil dan message == nil
@Test func blankMessageIsIgnored()            // say("  ") tidak menambah chat dan tidak memanggil adapter
@Test func missingAdapterReportsNotInstalled()// adapters kosong -> stageStatus["brainstorm"] == .failed("Claude belum terpasang")
```

Isi badan setiap tes sesuai komentarnya; nilai di komentar adalah assertion-nya.

- [ ] **Step 2: Jalankan, pastikan gagal.** Run: `scripts/test.sh --filter JobRunnerTests`
- [ ] **Step 3: Implementasikan.** Setiap effect menjadi satu `Task` yang disimpan menurut `runID`; event dari `runID` yang sudah tidak terdaftar dibuang. Slot dilepas di semua jalur keluar, dan tetap dipegang selama menunggu izin.
- [ ] **Step 4: Tulis isi demo.** Project `nail` dan `toko`. Pekerjaan: (a) "Pembayaran QRIS" alur fitur-baru di tahap per ticket: T01 Login lulus, T02 Bayar gagal Review sekali lalu lulus, T03 Laporan meminta izin `npm install chart-lib`, T04 bergantung pada T02; (b) "Laporan bulanan" di Grill me dengan tiga pertukaran pesan; (c) "Tombol login mati" alur perbaiki-bug di Coba; (d) "App kasir" alur matangkan-ide, selesai. Dokumen contoh berupa isi yang masuk akal dalam bahasa Indonesia, bukan lorem ipsum.
- [ ] **Step 5: Jalankan semua tes tiga kali untuk memastikan stabil.** Run: `for i in 1 2 3; do scripts/test.sh || break; done` Expected: PASS tiga kali.
- [ ] **Step 6: Commit** `git commit -m "Add agent protocol, demo agent and job runner"`

---

### Task 6: Data siap tampil

**Files:**
- Create: `Sources/NailCore/Presentation.swift`
- Test: `Tests/NailCoreTests/PresentationTests.swift`

**Interfaces — Produces:**

```swift
public struct TicketDot: Identifiable, Equatable, Sendable { public let id: String; public let agent: AgentID; public let needsOwner: Bool }
public struct PipelineItem: Identifiable, Equatable, Sendable {
    public let id: String, name: String, agent: AgentID
    public let status: StageStatus            // tahap per ticket: diturunkan dari status ticket
    public let dots: [TicketDot]              // paling banyak 6, yang butuh pemilik didahulukan
    public let overflow: Int
}
public func pipeline(for job: Job) -> [PipelineItem]
public struct Attention: Identifiable, Equatable, Sendable { public let id: String; public let jobID: UUID; public let ticketID: String?; public let stageID: String?; public let title: String; public let detail: String }
@MainActor public func attention(in runners: [JobRunner]) -> [Attention]
public extension AgentID { var displayName: String }        // Claude, Codex, Hermes
public extension StageKind { var label: String }            // Percakapan, Dokumen, Pecah ticket, Kerja, Cek, Coba
public extension Ticket { func statusLabel(in workflow: Workflow) -> String }
```

Label status: `Antre`, nama tahap yang berjalan, `Menunggu kuota`, `Butuh Anda`, `Digabung`, `Dibatalkan`.

- [ ] **Step 1: Tulis tes yang gagal**

```swift
@Test func dotsSitAtTheTicketStage()      // T01 di review, T02 di develop, T03 antre: dots review == [T01], develop == [T02], T03 tidak muncul
@Test func crowdedStageOverflows()        // 20 ticket di develop, T17 butuh pemilik: dots.count == 6, overflow == 14, dots[0].id == "T17"
@Test func perTicketStatusIsDerived()     // belum ada yang sampai: .notStarted; sebagian: .running; semua lewat: .done; satu butuh pemilik: .waitingOwner
@Test func attentionListsWhatWaits()      // spec menunggu persetujuan, izin ticket, kuota, Coba, readyToMerge: masing-masing satu entri; percakapan muncul hanya saat agent sudah menjawab
@Test func labelsAreIndonesian()          // keenam label status di atas
```

- [ ] **Step 2: Jalankan, pastikan gagal, implementasikan, jalankan lagi.** Run: `scripts/test.sh --filter PresentationTests` Expected akhir: PASS.
- [ ] **Step 3: Commit** `git commit -m "Add presentation data for the UI"`

---

### Task 7: Komponen SwiftUI dari affectUI

Baca sumber `components/<nama>-clean.tsx` sebelum menulis setiap komponen; ukuran, status, dan gerakannya ada di sana. Clone: `git clone https://github.com/flohoeller/affectui` lalu `git checkout 7d3bca6`, di luar repo ini.

**Files:**
- Modify: `Package.swift` (target executable `NailApp` di dalam `#if os(macOS)`)
- Create: `Sources/NailApp/NailApp.swift`, `Theme.swift`, `Snapshots.swift`, `Kit/*.swift`, `Views/KitGallery.swift`, `scripts/make-app.sh`, `.github/workflows/mac.yml`, `THIRD_PARTY_NOTICES.md`

**Interfaces — Produces:**

```swift
enum Theme { static func color(for: AgentID) -> Color; static let ease: Animation }   // plus token di bawah
struct SnapshotCase { let name: String; let size: CGSize; let view: AnyView }
@MainActor enum Snapshots { static let cases: [SnapshotCase]; static func write(to directory: URL) throws }
enum RunState { case running(since: Date), success(Duration), failed(String) }
struct Decision: Identifiable { let id: String, title: String, detail: String?, primary: String, secondary: String? }
struct TrackerStep: Identifiable { let id: String, label: String; let state: StageStatus }
struct DocNode: Identifiable { let id: String, name: String; var children: [DocNode]? }
```

| Komponen | Signature | Dipakai untuk |
|---|---|---|
| Button | `KitButtonStyle(_ role: .primary/.secondary/.ghost/.destructive, loading: Bool = false)` | semua tombol |
| Icon Button | `IconButton(systemImage:help:action:)` | header, aksi baris |
| Badge | `Badge(_ text: String, tone: .neutral/.running/.waiting/.success/.danger)` | status ticket |
| Kbd | `Kbd(_ keys: String)` | ⌘K, ⌘N |
| Card | `.kitCard()` | panel |
| Segmented Control | `KitSegmented(selection:options:label:)` | tab layar ticket |
| Text Field, Text Area | `KitTextField(_:text:)`, `KitTextArea(_:text:onSubmit:)` | percakapan, catatan |
| Select, Switch | `KitSelect(selection:options:label:)`, `KitSwitch(_:isOn:)` | pilih agent dan skill |
| Spinner, Thinking Loader | `Spinner()`, `ThinkingLoader(phase: String, done: Bool)` | agent sedang bekerja |
| Tool Call Card dan Group | `ToolCallCard(name:summary:state:output:)`, `ToolCallGroup(label:content:)` | aktivitas agent |
| Decision Inbox | `DecisionInbox(decisions:onDecide:)` | "Butuh Anda", permintaan izin |
| Progress Tracker | `ProgressTracker(title:steps:)` | langkah satu ticket |
| Smart Recommendation | `Recommendation(title:reason:alternatives:onAccept:)` | saran alur |
| Code Block, Tree View | `CodeBlock(_:)`, `DocTree(nodes:selection:)` | perintah, daftar dokumen |
| Empty State, Message Actions | `EmptyState(title:detail:action:)`, `MessageActions(onCopy:onRetry:)` | layar kosong, balasan agent |

Setelah komponen di atas, buat juga semua komponen gratis lainnya dengan pola penamaan yang sama (`Kit` + nama): Avatar, Breadcrumb, Change Summary, Checkbox, Color Picker, Comment Thread, Context Menu, Date Picker, Dialog, Dropdown Menu, Email Draft, Filter Menu, Form Field, Hover Card, Notification Stack, Number Input, OTP Input, Pagination, Popover, Profile Menu, Rating, Reaction Bar, Resizable, Scroll Area, Separator, Skeleton, Tag Input, Time Picker, Tips Panel, Toggle Group, Tooltip, ditambah efek Number Ticker, Shimmer, Text Reveal, dan Grid Background.

**Token:** lihat tabel di bagian 10 spec. Font SF Pro 14 pt untuk isi dan SF Mono untuk id dan perintah. Gerakan: `timingCurve(0.22, 1, 0.36, 1)`, 360 sampai 460 ms; hover 140 ms; langsung terjadi dengan Reduce Motion.

- Teks bawaan komponen diterjemahkan: "2 butuh jawaban Anda", "Semua beres", "Memakai 3 alat · 2,4 dtk", "Tampilkan semua".

- [x] **Step 1: Kerangka target dan foto layar.** Argumen `--snapshot <folder>` menulis semua `Snapshots.cases` lalu keluar dengan kode 0. Setiap view dimuat di `NSHostingView` dalam `NSWindow` di luar layar dan diambil dengan `cacheDisplay`, karena `ImageRenderer` tidak menggambar kontrol AppKit.
- [x] **Step 2: Tulis `scripts/make-app.sh`.** `swift build -c release --product NailApp`, bungkus menjadi `build/Nail.app` dengan `Info.plist` (`com.julianreza.nail`, minimum 26.0), lalu `codesign --sign - --force`.
- [x] **Step 3: Tulis `mac.yml`.** Berjalan pada push ke `claude/**` dan `main`, `runs-on: macos-26`: `swift test`, `scripts/make-app.sh`, `build/Nail.app/Contents/MacOS/NailApp --snapshot shots`, lalu unggah `shots` dan `Nail.app` (dizip dengan `ditto -c -k --keepParent`) sebagai artifact.
- [x] **Step 4: Tulis `Theme.swift` dan komponen** di tabel, satu file per komponen. Setiap komponen memiliki status yang ada di sumbernya: hover, ditekan, fokus keyboard, nonaktif, dan status khususnya (berjalan, berhasil, gagal).
- [x] **Step 5: `KitGallery`** menampilkan semua komponen dalam semua statusnya, dibuka lewat menu Jendela → Galeri Komponen. Foto didaftarkan per halaman desain (`kit-dasar`, `kit-menu`, `kit-data`, `kit-agent`, masing-masing terang dan gelap) supaya bisa dibandingkan langsung dengan `docs/design/`.
- [x] **Step 6: `THIRD_PARTY_NOTICES.md`** memuat teks lisensi MIT affectUI lengkap dengan "Copyright (c) 2026 Florian Höller (adfects)", ikut dibungkus ke `Nail.app`, dan dapat dibuka dari jendela About.
- [ ] **Step 7: Push dan periksa hasilnya.** (sudah di-push; dua run terakhir masih `queued` di runner macOS, jadi langkah ini belum bisa dinyatakan lulus — lihat catatan di akhir rencana) Run: `gh api "repos/julianreza/nail/actions/runs?branch=claude/compassionate-mccarthy-4puwmo&per_page=1"` Expected: `conclusion: success`. Unduh artifact `shots` lewat `gh api` dan bandingkan dengan `.github/assets/showcase/*` di repo affectUI. Kalau unduhan ditolak jaringan, minta pemilik membuka artifact itu; jangan menyatakan tampilannya sudah diperiksa.
- [x] **Step 8: Commit** `git commit -m "Add SwiftUI component kit based on affectUI"`

---

### Task 8: Kerangka app, rel alur, dan layar pekerjaan

Sebelum menulis tampilan, pakai skill `frontend-design:frontend-design` bersama arah di bawah. Semua kontrol berasal dari `Kit/`.

**Files:**
- Create: `Sources/NailApp/AppModel.swift`; `Views/RootView.swift`, `SidebarView.swift`, `PipelineView.swift`, `JobView.swift`, `TicketRow.swift`, `DocumentPanel.swift`
- Modify: `NailApp.swift`, `Snapshots.swift`

**Interfaces — Produces:**

```swift
@MainActor @Observable final class AppModel {
    var runners: [JobRunner]; var workflows: [Workflow]; var selection: Selection?; let slots: AgentSlots
    enum Selection: Hashable { case job(UUID), ticket(job: UUID, id: String), workflows, agents }
    static func demo(speed: Double) -> AppModel
}
```

- **Ciri khas: rel alur**, rancangan Nail sendiri. Satu garis menerus di atas layar. Bagian yang sudah lewat terisi, tahap aktif menyala, dan setiap ticket adalah titik berwarna agent yang bergeser di sepanjang rel saat pindah tahap (`matchedGeometryEffect`, 450 ms). Ini satu-satunya animasi besar di app.
- Kuning hanya untuk "Butuh Anda". Tidak ada gradasi dekoratif atau kartu di dalam kartu.
- Jendela minimum 1000×640. Di bawah lebar 1200, panel Dokumen menjadi inspector yang bisa dibuka-tutup.
- Rel dengan banyak tahap bisa digeser mendatar dan otomatis menampilkan tahap aktif.

- [x] **Step 1: Bangun layar pekerjaan** sesuai sketsa spec bagian 10, dibuka dengan `AppModel.demo(speed: 1)`: sidebar (project, pekerjaan, "Butuh Anda (n)"), rel, daftar ticket, panel Dokumen dengan `DocTree` dan isi markdown. Baris ticket menampilkan judul, nama dan warna agent, `Badge` status, dan aktivitas terakhir. Tombol keputusan (Setujui, Lanjut, Puas, Gabung) selalu di satu tempat, kanan bawah rel.
- [x] **Step 2: Daftarkan foto layar.** `job-gelap`, `job-terang` (1440×900), `job-sempit` (1000×640), `job-padat` (12 tahap, 20 ticket, judul 90 huruf).
- [x] **Step 3: Push dan periksa foto layar** dengan cara Task 7 Step 7.
- [x] **Step 4: Perbaiki yang terlihat salah** (teks terpotong, kontras kurang dari 4.5:1, tumpang tindih), push, periksa lagi.
- [x] **Step 5: Commit** `git commit -m "Add app shell with pipeline rail and job screen"`

---

### Task 9: Percakapan, ticket, Coba, dan permintaan izin

**Files:**
- Create: `Sources/NailApp/Views/ConversationView.swift`, `TicketDetailView.swift`, `TryOutView.swift`, `PermissionBanner.swift`, `TicketPlanView.swift`
- Modify: `JobView.swift` (memilih isi menurut tahap aktif), `Snapshots.swift`

**Interfaces — Consumes:** `JobRunner` (`chats`, `thinking`, `permissions`, `say`, `acceptConversation`, `answer`, `changeAgent`, `send`), `checkTicketPlan`.

- [x] **Step 1: `ConversationView`.** Kiri percakapan, kanan draf dokumen yang ikut berubah. Header menampilkan agent dan skill aktif; `ThinkingLoader` tampil selama agent bekerja. Return mengirim, Shift-Return baris baru. Tombol Lanjut mati sebelum ada draf.
- [x] **Step 2: `TicketPlanView`.** Daftar ticket usulan dengan ketergantungan dan poin spec yang dicakup. Isu dari `checkTicketPlan` tampil di atas; Setujui mati kalau ada yang `blocksApproval`.
- [x] **Step 3: `TicketDetailView`.** Langkah sesuai alur (`ProgressTracker`), aktivitas (`ToolCallGroup`), temuan, file yang berubah. Tombol Hentikan, Ulangi tahap, Ganti agent. Penyebab "Butuh Anda" ditulis sebagai kalimat beserta tombol yang menyelesaikannya.
- [x] **Step 4: `PermissionBanner`.** Memakai gaya `DecisionInbox`: perintah dalam SF Mono dan tiga tombol: "Izinkan sekali", "Izinkan untuk project ini", "Tolak". Tidak ada tombol default untuk Return.
- [x] **Step 5: `TryOutView`.** Hasil tes gabungan (peringatan kalau gagal), tombol Jalankan (di demo menampilkan "Mode demo: tidak ada app yang dijalankan"), kolom catatan, tombol "Jadikan ticket" dan "Puas".
- [x] **Step 6: Foto layar** `percakapan`, `rencana-ticket-bermasalah`, `ticket-butuh-anda`, `izin`, `coba-tes-gagal`; push dan periksa seperti Task 8 Step 3 dan 4.
- [x] **Step 7: Commit** `git commit -m "Add conversation, ticket, try-out and permission screens"`


**Catatan Task 9 (24 Desember 2026).** Layar Percakapan, Rencana ticket, Rinci ticket, Coba, dan Butuh Anda hidup di `Views/`; isi `JobView` mengikuti tahap aktif (`Job.activeStage`). Tombol Lanjut, Ulangi tahap, Sudah sesuai, Ulangi ticket, Hentikan, Jadikan ticket, Puas, dan Gabung semuanya lewat `JobRunner`; teks yang belum ada di NailCore (isi perubahan kode, daftar tes gabungan per tes, ganti agent per ticket) sengaja tidak ditampilkan. `scripts/test.sh` lulus 89 tes; `scripts/make-app.sh` lulus. Foto `percakapan`, `rencana-ticket-bermasalah`, `ticket-butuh-anda`, `izin`, `coba-tes-gagal`, dan `butuh-anda` sudah diperiksa terang dan gelap bersama `job`, `job-sempit`, dan `job-padat`. Yang tidak bisa diperiksa di mesin ini: klik dan fokus keyboard yang sungguhan, karena Mac ini tidak memberi izin Screen Recording atau Apple Events; alurnya diuji lewat tindakan yang sama dengan `--demo-verify`, dan app dibuka dengan `--demo-log` untuk membuktikan ticket bergerak di RunLoop app.

**Penyimpangan dari teks Task 9:** "Perubahan kode" disembunyikan karena NailCore hanya melaporkan jumlah file yang berubah, bukan isinya; "Ganti agent" hanya ada di layar Percakapan untuk agent tahap, karena mesin belum punya ganti agent per ticket; daftar tes gabungan per tes tidak ada, jadi hanya ringkasan `CombinedTests` yang tampil.

---

### Task 10: Pekerjaan baru dan penyusun alur

**Files:**
- Create: `Sources/NailApp/Views/NewJobSheet.swift`, `WorkflowEditorView.swift`, `StageInspector.swift`, `SkillPicker.swift`; `Sources/NailCore/SkillInfo.swift`
- Modify: `AppModel.swift`, `Snapshots.swift`
- Test: `Tests/NailCoreTests/SkillInfoTests.swift`

**Interfaces — Produces:** `public struct SkillInfo: Identifiable, Hashable, Sendable { public let id, name, summary: String; public let kinds: [StageKind]; public static let builtIns: [SkillInfo] }`, ditambah `keamanan`, `performa`, dan `riset` untuk tahap sisipan.

- [x] **Step 1: Tes** `everyBuiltInStageHasASkill`: setiap `stage.skill` yang tidak kosong di `Workflow.builtIns` ada di `SkillInfo.builtIns`, dan `kinds` skill itu memuat jenis tahapnya. Jalankan, implementasikan, lulus.
- [x] **Step 2: `NewJobSheet` (⌘N).** Pilih project, tulis pekerjaan. Setelah berhenti mengetik 400 ms, saran alur dan alasannya muncul sebagai `Recommendation`, dengan alur lain sebagai alternatif. Tahap bisa dimatikan atau disisipkan untuk pekerjaan ini saja. Tahap `isOptional` ditandai "opsional".
- [x] **Step 3: `WorkflowEditorView`.** Rel yang sama dengan layar pekerjaan, dengan geser untuk memindah, `(+)` di antara tahap, dan `StageInspector` di bawahnya: jenis, nama, skill, agent, model, masukan, persetujuan. Isu `WorkflowDraft` ditampilkan pada tahap terkait; Simpan mati selama ada isu. Gandakan dan Hapus tersedia, dan pindah tahap juga bisa lewat ⌥← dan ⌥→.
- [x] **Step 4: `SkillPicker`.** Daftar skill sesuai jenis tahap dengan penjelasan satu kalimat, bisa dicari.
- [x] **Step 5: Foto layar** `pekerjaan-baru`, `penyusun-alur`, `penyusun-alur-tidak-sah`; push dan periksa.
- [x] **Step 6: Commit** `git commit -m "Add new job sheet and workflow editor"`


**Catatan Task 10 (24 Desember 2026).** SkillInfo dan tesnya sudah ada sejak sebelumnya dan tidak dibuat ulang. `NewJobSheet` (⌘N dan tombol sidebar) memakai `suggestWorkflow` dengan jeda 400 ms, tahap bisa dimatikan atau disisipkan untuk pekerjaan itu saja, dan Mulai mati dengan alasan selama teks kosong atau alurnya tidak sah. Pekerjaan baru berjalan dengan agent palsu untuk Claude, Codex, dan Hermes lewat `AgentSlots` milik `AppModel`, muncul di sidebar, dan langsung terbuka; `--newjob-verify` membuktikan tahap sisipan ikut dijalankan sampai digabung. `WorkflowEditorView`, `StageInspector`, dan `SkillPicker` memakai `WorkflowDraft` untuk semua perubahan; baris "Alur" di sidebar aktif. "Ubah alur" pada layar pekerjaan membuka salinan alur pekerjaan itu dan menyimpannya lewat `JobRunner.editWorkflow` (tes NailCore baru), dengan kalimat jelas saat tahap yang sudah mulai ditolak. Pindah layar dengan perubahan belum disimpan ditanya dulu, dan Hapus tahap maupun Hapus alur perlu konfirmasi. Geser tahap bisa lewat seret, tombol Kiri/Kanan, dan ⌥← / ⌥→; setiap tombol punya label VoiceOver. `scripts/test.sh` lulus 92 tes; `scripts/make-app.sh` lulus; foto `pekerjaan-baru`, `penyusun-alur`, `penyusun-alur-tidak-sah`, `dokumen-setuju` (1000x640), dan `butuh-anda-padat` (1000x640, 20 entri) diperiksa terang dan gelap bersama semua foto lama.

**Penyimpangan Task 10:** desain Pekerjaan-baru berupa layar penuh, tetapi petunjuk pemilik menyebut sheet, jadi dipakai sheet 1100x820 dengan isi yang sama; pilihan jadwal "Sekarang / Malam ini" tidak dibuat karena penjadwalan baru ada di Task 12; "Paling banyak bersamaan" dan "Pesan tambahan untuk agent" di inspector desain tidak ditampilkan karena `Stage` belum punya kolomnya; alur buatan dan isi formulir hanya bertahan selama app terbuka karena penyimpanan belum ada.

---

### Task 11: Menu bar, notifikasi, pencarian cepat, pengaturan agent

**Files:**
- Create: `Sources/NailApp/Views/MenuBarView.swift`, `CommandPalette.swift`, `AgentSettingsView.swift`; `Sources/NailApp/Notifier.swift`; `Sources/NailCore/PaletteSearch.swift`; `README.md`
- Modify: `NailApp.swift`, `Snapshots.swift`
- Test: `Tests/NailCoreTests/PaletteSearchTests.swift`

**Interfaces — Produces:** `public struct PaletteItem: Identifiable, Equatable, Sendable { public let id, title, subtitle: String }` dan `public func searchPalette(_ query: String, in items: [PaletteItem]) -> [PaletteItem]`.

- [ ] **Step 1: Tes** `searchPalette`: tidak peka huruf besar; "lap" menemukan "Laporan bulanan"; awalan kata lebih dulu daripada isi tengah kata; query kosong mengembalikan semua sesuai urutan asal; tanpa kecocokan mengembalikan `[]`. Jalankan, implementasikan, lulus.
- [ ] **Step 2: `CommandPalette` (⌘K).** Pekerjaan, ticket, dokumen, alur, dan "Butuh Anda". Panah, Return, Esc.
- [ ] **Step 3: `MenuBarExtra`** dengan jumlah "Butuh Anda" dan daftarnya; klik membuka layar terkait.
- [ ] **Step 4: `Notifier`.** Satu notifikasi per `Attention` baru, tidak diulang untuk yang sama, dan tidak muncul saat layar terkait sedang terbuka. Izin notifikasi diminta saat pertama kali diperlukan.
- [ ] **Step 5: `AgentSettingsView`.** Status Claude, Codex, Hermes (di demo dari `health()` palsu; Codex dan Hermes ditulis "Menyusul"), dan batas agent bersamaan 1 sampai 8.
- [ ] **Step 6: `README.md`** berbahasa Indonesia: apa itu Nail, cara membuka `Nail.app` dari artifact (tidak dinotarisasi, jadi pertama kali lewat System Settings → Privacy & Security → Open Anyway), cara build sendiri dengan `scripts/make-app.sh`, cara menjalankan tes.
- [ ] **Step 7: Foto layar** `pencarian`, `pengaturan-agent`; push, periksa, dan jalankan `scripts/test.sh` lengkap. Expected: PASS.
- [ ] **Step 8: Commit** `git commit -m "Add menu bar, notifications, quick search and agent settings"`

---

### Task 12: Fitur tambahan

**Files:**
- Create: `Sources/NailCore/History.swift`, `Comments.swift`, `Schedule.swift`; `Sources/NailApp/Views/TimelineView.swift`, `AwaySummaryView.swift`, `AgentScoresView.swift`, `ScheduleSheet.swift`, `DocumentComments.swift`
- Modify: `JobRunner.swift` (mencatat riwayat), `AppModel.swift`, `Snapshots.swift`
- Test: `Tests/NailCoreTests/HistoryTests.swift`, `CommentsTests.swift`, `ScheduleTests.swift`

**Interfaces — Produces:**

```swift
public struct RunRecord: Identifiable, Codable, Hashable, Sendable {
    public enum Outcome: String, Codable, Sendable { case succeeded, checkFailed, failed, cancelled }
    public let id: UUID; public let jobID: UUID; public let ticketID: String?
    public let stageID: String, stageName: String; public let agent: AgentID
    public let start: Date; public var end: Date?; public var waits: [DateInterval]; public var outcome: Outcome?; public var rating: Int?
}
public struct AwaySummary: Equatable, Sendable { public let finished: Int, failed: Int, waiting: Int }
public func awaySummary(records: [RunRecord], attention: Int, since: Date) -> AwaySummary?   // nil kalau tidak ada yang berubah
public struct AgentScore: Equatable, Sendable { public let agent: AgentID; public let stageName: String; public let average: Double; public let count: Int }
public func agentScores(_ records: [RunRecord]) -> [AgentScore]        // hanya yang dinilai; per tahap, tertinggi dulu
public struct DocComment: Identifiable, Codable, Hashable, Sendable { public let id: UUID; public let section: String; public var text: String; public var resolved: Bool }
public func revisionMessage(for comments: [DocComment]) -> String?     // nil kalau tidak ada yang terbuka
public struct ScheduledStart: Identifiable, Codable, Hashable, Sendable { public let id: UUID; public let jobID: UUID; public let ticketID: String?; public let at: Date }
public func dueStarts(_ all: [ScheduledStart], now: Date, appOpenedAt: Date) -> (start: [ScheduledStart], ask: [ScheduledStart])
```

- [ ] **Step 1: Tulis tes yang gagal.** `awaySummary` menghitung hanya catatan yang berakhir setelah `since` dan nil kalau semuanya nol; `agentScores` merata-rata 5 dan 4 menjadi 4.5 dan mengabaikan yang tidak dinilai; nilai di luar 1 sampai 5 ditolak; `revisionMessage` memuat nama bagian dan teks komentar terbuka saja; jadwal sebelum `appOpenedAt` masuk `ask`, sesudahnya masuk `start`, yang belum waktunya tidak masuk keduanya.
- [ ] **Step 2: Jalankan (gagal), implementasikan, jalankan lagi (lulus).** Run: `scripts/test.sh`
- [ ] **Step 3: Bangun tampilannya**, termasuk label dan warna project di sidebar. Foto layar `linimasa`, `ringkasan-kembali`, `penilaian-agent`, `komentar`; push dan periksa.
- [ ] **Step 4: Commit** `git commit -m "Add history, ratings, schedules and document comments"`

---

### Task 13: Penilaian pemilik

- [ ] **Step 1: Serahkan `Nail.app` dan foto layar.** Sebutkan apa yang sudah diperiksa lewat foto dan apa yang hanya bisa dinilai di Mac: animasi rel, notifikasi, menu bar, rasa saat dipakai.
- [ ] **Step 2: Catat tanggapan pemilik** di `docs/superpowers/specs/2026-12-23-nail-agent-workflow-app-design.md` bagian 10 dan perbaiki. Rencana 2 baru ditulis setelah pemilik puas dengan tampilannya.

## Catatan pelaksanaan Task 7 (24 Desember 2026)

- Yang selesai: komponen di `Sources/NailApp/Kit/` (56 file), galeri empat halaman di `Sources/NailApp/Views/`, `Snapshots` (argumen `--snapshot <folder> [halaman]`), `scripts/make-app.sh`, `.github/workflows/mac.yml`, `THIRD_PARTY_NOTICES.md`, jendela Tentang.
- Yang diperiksa: `scripts/test.sh` lulus (19 tes NailCore), `scripts/make-app.sh` menghasilkan `build/Nail.app`, `build/Nail.app/Contents/MacOS/NailApp --snapshot` menulis 8 foto (empat halaman, terang dan gelap). Foto itu ditelusuri satu per satu; kontras teks 4.5:1 ke atas (teks 11,8:1; teks kedua 5,2:1 terang / 6,0:1 gelap; teks coral 5,2:1; teks di atas coral 4,9:1).
- Yang belum diperiksa: gerakan (hover, tekan, kilau), cincin fokus keyboard yang sungguhan, dan rasa saat dipakai. Itu hanya bisa dinilai di Mac.
- Sisa: langkah 7 (CI) menunggu runner; foto layar juga bisa dilihat lewat GHA artifact `shots` setelah run selesai.
- Perintah yang sama dijalankan lokal dan lulus; commit `1c0b299` gagal di CI pada langkah `actions/checkout` karena SHA yang baru di-push belum terlihat runner.
