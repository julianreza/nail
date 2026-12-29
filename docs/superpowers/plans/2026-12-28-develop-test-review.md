# Develop, Test, dan Review Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Pekerjaan nyata di Nail berjalan dari rencana ticket sampai tergabung di branch utama, dengan beberapa ticket dikerjakan Claude bersamaan.

**Architecture:** `NailCore` mendapat empat bagian mandiri: proses, git, sandbox, dan profil project. `ProjectOperations` merangkainya dan menggantikan `FakeOperations` di project nyata. `Job` tetap mesin status murni, `JobRunner` tetap yang menjalankan efeknya, dan `ClaudeAdapter` tetap satu proses per giliran.

**Tech Stack:** Swift 6.2, SwiftUI, Swift Testing, GRDB 7.12.1, git, `sandbox-exec`, Claude Code 2.1.348 ke atas.

**Spec:** `docs/superpowers/specs/2026-12-28-develop-test-review-design.md`

## Global Constraints

- `NailCore` tanpa dependency pihak ketiga dan tetap bisa dibangun di Linux. Yang memakai `sandbox-exec` diberi `#if os(macOS)`, termasuk tesnya.
- Tes dan pemeriksaan tidak menyentuh `~/Library/Application Support/com.julianreza.nail/`, akun Supabase, atau repo pemilik. App dijalankan dengan `--data <folder>` sampai Task 11.
- Tes sandbox memakai folder di bawah home (`~/.nail-tes-<uuid>`, dihapus setelahnya), bukan `/tmp`. Sandbox Claude mengizinkan `/tmp/claude-*`, sehingga hasil di sana menyesatkan.
- Nail tidak pernah memakai mode yang melewati semua izin, tidak melakukan push, dan tidak mengubah setelan Claude Code pribadi.
- Semua git milik Nail memakai `-c core.hooksPath=/dev/null -c core.fsmonitor=false -c core.quotepath=false`, `GIT_TERMINAL_PROMPT=0`, dan daftar file dibaca dengan `-z`.
- Field baru di `Job`, `Ticket`, `RunRecord`, dan `SavedJob` harus opsional. Pekerjaan pemilik yang tersimpan sekarang harus tetap terbuka.
- Pesan yang masuk `OwnerReason`, `AgentFailure`, dan `CombinedTests.summary` ikut terunggah atau tampil di luar detail ticket. Jangan mengisinya dengan path, keluaran perintah, atau potongan kode.
- Teks app dalam bahasa Indonesia. Tes baru di file `@Suite struct` bernama sama dengan filenya.
- Jalankan tes dengan `scripts/test.sh`, bukan `swift test` polos. Jangan menjalankan dua build bersamaan di folder yang sama. Pakai `--filter` selama satu task, lalu tes lengkap di akhir task.
- Kerja di worktree dan branch `claude/develop-test-review`. Commit per task; push dan merge hanya atas izin pemilik.
- Nail milik pemilik tetap memakai versi sekarang sampai Task 11. Karena itu fitur setengah jadi di branch ini tidak perlu disembunyikan.
- Fixture tes dibaca lewat `#filePath`, dan foldernya dikecualikan (`exclude`) di `Package.swift`.

## Review Focus

1. File yang ikut disalin seperti `.env` tidak ada di `.gitignore`: Nail tidak boleh memasukkannya ke commit. → Task 7
2. Worktree berada di path berspasi ("Application Support"), dan nama file berisi spasi atau huruf non-ASCII: commit, diff, dan sandbox tetap benar. → Task 2 dan 3
3. Agent membuat symlink ke file di luar worktree: Nail tidak ikut membaca atau memindahkan tujuannya. → Task 7
4. Pemilik menjawab izin setelah ticketnya dihentikan atau Nail kehilangan prosesnya: tidak crash, tidak ada jatah agent yang bocor. → Task 8
5. Pemilik berganti branch atau meng-commit di folder project selagi ticket berjalan: Gabung menjelaskan penghalang dan tidak mengubah apa pun. → Task 7

## File Structure

| File | Tanggung jawab |
|---|---|
| `Sources/NailCore/Project/ProcessRunner.swift` (baru) | Menjalankan, membatasi waktu, dan menghentikan proses beserta anaknya |
| `Sources/NailCore/Project/GitRepository.swift` (baru) | Semua perintah git |
| `Sources/NailCore/Project/Sandbox.swift` (baru) | Batas baca, tulis, dan jaringan untuk Claude dan `sandbox-exec` |
| `Sources/NailCore/Project/ProjectProfile.swift` (baru) | Perintah project dan tebakannya |
| `Sources/NailCore/Project/ProjectOperations.swift` (baru) | Worktree per ticket, commit, tes, penggabungan |
| `Sources/NailCore/JobOperations.swift` (baru, dipindah dari `JobRunner.swift`) | Protocol dan `FakeOperations` |
| `Sources/NailCore/Job.swift`, `JobMachine.swift`, `Ticket.swift` | Status dan event baru |
| `Sources/NailCore/JobRunner.swift`, `Agent.swift` | Giliran ticket, jatah, izin, pemulihan |
| `Sources/NailCore/Claude/*` | Tahap Kerja dan Cek, serta protokol izin |
| `Sources/NailStore/*` | Migrasi v3: profil dan catatan proses |
| `Resources/skills/{develop,test,review,catat}/SKILL.md` (baru) | Cara kerja tiap tahap |
| `Sources/NailApp/Views/ProjectSetupCard.swift`, `TicketChangesView.swift`, `MergeCard.swift` (baru) | Layar baru |
| `Sources/NailApp/AppDevelop.swift` (baru) | Tindakan pemilik untuk Develop |

---

### Task 1: Proses dan tiga pembuktian

**Files:**
- Create: `Sources/NailCore/Project/ProcessRunner.swift`
- Modify: `Sources/NailCore/Claude/ClaudeAdapter.swift` (`Child` diganti), spec bagian 5
- Test: `Tests/NailCoreTests/ProcessRunnerTests.swift`

**Interfaces (Produces):**

```swift
public struct ProcessResult: Sendable, Equatable {
    public let status: Int32
    /// stdout dan stderr digabung, paling banyak 200 KB terakhir.
    public let output: String
    public let timedOut: Bool
    public var succeeded: Bool { status == 0 && !timedOut }
}
public struct ProcessMark: Codable, Sendable, Hashable { public let pid: Int32; public let startedAt: Date }

public final class ManagedProcess: Sendable {
    public init(_ executable: URL, _ arguments: [String], in directory: URL, environment: [String: String])
    /// Dipanggil setelah proses berjalan.
    public func start(onLine: @escaping @Sendable (Data) -> Void) throws -> ProcessMark
    public func write(_ line: Data)          // stdin; aman kalau prosesnya sudah mati
    public func closeInput()
    public func wait() async -> ProcessResult
    public func stop()                       // idempotent, juga sebelum start
    public static func run(_ executable: URL, _ arguments: [String], in directory: URL,
                           environment: [String: String], timeout: Duration?) async -> ProcessResult
    /// Menghentikan proses dan keturunannya, hanya kalau waktu mulainya masih cocok.
    public static func stopLeftover(_ mark: ProcessMark)
}
```

Proses dibuat dengan `posix_spawn` dan `POSIX_SPAWN_SETPGROUP`. `stop()` mencatat keturunan lewat `ps -axo pid=,ppid=,pgid=` **sebelum** mengirim SIGTERM ke grup dan keturunan itu, lalu SIGKILL setelah 3 detik ke yang masih ada. stdin memakai pipe dengan `F_SETNOSIGPIPE` (macOS) atau SIGPIPE diabaikan (Linux).

- [ ] **Step 1: Tulis tes yang gagal**

```swift
@Test func stoppingAlsoStopsChildren() async throws {
    // sh menyalakan dua anak, salah satunya di grup lain (set -m), lalu mencetak pid keduanya.
    let pids = try await startTree()
    process.stop()
    #expect(await eventually(within: .seconds(5)) { pids.allSatisfy { kill($0, 0) != 0 } })
}
@Test func timeoutReportsItself() async {
    let result = await ManagedProcess.run(sh, ["-c", "sleep 30"], in: tmp, environment: [:], timeout: .milliseconds(200))
    #expect(result.timedOut && !result.succeeded)
}
@Test func longOutputKeepsTheEnd() async {
    let result = await ManagedProcess.run(sh, ["-c", "yes awal | head -n 100000; echo AKHIR"], in: tmp, environment: [:], timeout: nil)
    #expect(result.output.hasSuffix("AKHIR\n") && result.output.utf8.count <= 200_000)
}
@Test func writingToADeadProcessIsHarmless() async throws { /* start "true", wait, write(Data("x".utf8)) */ }
@Test func leftoverWithAnotherStartTimeIsLeftAlone() async throws {
    let mark = try sleeper.start { _ in }
    ManagedProcess.stopLeftover(ProcessMark(pid: mark.pid, startedAt: mark.startedAt.addingTimeInterval(-60)))
    #expect(kill(mark.pid, 0) == 0)
}
```

- [ ] **Step 2:** `scripts/test.sh --filter ProcessRunnerTests`. Expected: gagal dibangun, tipe belum ada.
- [ ] **Step 3:** Buat `ProcessRunner.swift`, lalu ganti `Child` di `ClaudeAdapter` dengan `ManagedProcess`. Waktu mulai dibaca dari `ps -o lstart=` dengan `LC_ALL=C`.
- [ ] **Step 4:** `scripts/test.sh --filter "ProcessRunnerTests|ClaudeTests"`. Expected: PASS.
- [ ] **Step 5: Tiga pembuktian** dengan skrip sekali pakai di folder sementara dan `~/.nail-tes-*`, model `haiku`:
  1. Claude menjalankan `node` yang membuka port, baik di depan maupun lewat Bash latar belakang. Setelah `stop()`, kedua port tertutup dalam 5 detik.
  2. `sandbox-exec` dengan `(deny file-read* (subpath "<home>"))` lalu `(allow file-read* …)` untuk worktree, `.git`, dan cache: `npm test`, `git status`, dan `swift build --disable-sandbox` berhasil; membaca file lain di home gagal.
  3. Kirim `control_response` jenis allow dan deny ke `--permission-prompt-tool stdio`. Simpan baris mentahnya sebagai `Tests/NailCoreTests/Fixtures/izin-claude.jsonl`, dengan id sesi dan path pribadi diganti.
- [ ] **Step 6:** Catat hasilnya di bagian 5 spec. **Kalau salah satu tidak terbukti, berhenti dan bicarakan dengan pemilik** sebelum Task 2.
- [ ] **Step 7:** Commit `Run and stop whole process trees`.

### Task 2: Git

**Files:**
- Create: `Sources/NailCore/Project/GitRepository.swift`
- Test: `Tests/NailCoreTests/GitRepositoryTests.swift`

**Interfaces:**
- Consumes: `ManagedProcess.run`.
- Produces:

```swift
public enum GitIssue: Error, Equatable, Sendable {
    case notARepository, notTheRoot, noCommit, detached, hasSubmodules
    public var message: String { get }
}
public struct GitFailure: Error, Sendable { public let command: String, output: String }   // hanya untuk log lokal
public struct FileChange: Codable, Hashable, Sendable {
    public enum Kind: String, Codable, Sendable { case added, modified, deleted, renamed }
    public let path: String, kind: Kind, isSymlink: Bool
}
public enum MergeOutcome: Equatable, Sendable { case merged(String), conflicted }
public enum ForwardBlock: Error, Equatable, Sendable { case wrongBranch(String), uncommitted([String]), diverged }

public struct GitRepository: Sendable {
    public init(root: URL)
    public static func issue(at root: URL) async -> GitIssue?
    public static func filesForFirstCommit(at root: URL) async throws -> [String]
    public static func prepare(at root: URL) async throws            // git init -b main, add, commit
    public func currentBranch() async throws -> String
    public func head(_ ref: String) async throws -> String
    public func contains(_ commit: String, in ref: String) async throws -> Bool
    public func uncommitted(at folder: URL) async throws -> [FileChange]
    public func createBranch(_ name: String, at commit: String) async throws
    public func deleteBranch(_ name: String) async throws
    public func addWorktree(_ folder: URL, branch: String) async throws
    public func removeWorktree(_ folder: URL) async throws
    /// Nil kalau tidak ada yang berubah.
    public func commit(_ folder: URL, message: String, excluding: [String]) async throws -> String?
    public func changes(from: String, to: String) async throws -> [FileChange]
    public func diff(from: String, to: String, path: String?) async throws -> String
    public func merge(_ ref: String, into folder: URL, keepConflict: Bool) async throws -> MergeOutcome
    public func conflictMarkers(in folder: URL) async throws -> [String]
    public func restore(_ paths: [String], to commit: String, in folder: URL) async throws
    /// Menyimpan isi sekarang di `refs/nail/cadangan/<nama>`, lalu mengembalikan folder ke `commit`.
    public func reset(_ folder: URL, to commit: String, keepingAs name: String) async throws
    public func fastForward(_ branch: String, to ref: String) async throws(ForwardBlock)
}
```

Commit Nail memakai identitas git pemilik; kalau kosong, `Nail <nail@localhost>`. `uncommitted` dan `fastForward` mengabaikan `docs/ai/`.

- [ ] **Step 1: Tulis tes yang gagal.** Setiap tes membuat repo di folder sementara bernama `repo uji é`:

```swift
@Test func problemsAreNamed()                 // notARepository, notTheRoot (subfolder), noCommit, detached, hasSubmodules
@Test func hooksNeverRun()                    // .husky/pre-commit lewat core.hooksPath, post-merge, post-checkout: file penanda tidak muncul
@Test func commitLeavesOutExcludedFiles()     // excluding ["docs/ai", ".claude", ".env"]; `changes` tidak memuatnya, filenya tetap ada di disk
@Test func namesWithSpacesAndAccentsSurvive() // "catatan harian é.txt" muncul persis di changes dan diff
@Test func conflictIsReportedAndCleanedUp()   // keepConflict false: .conflicted dan `uncommitted` kosong
@Test func keptConflictLeavesMarkers()        // keepConflict true: conflictMarkers == ["a.txt"]; setelah diperbaiki, commit() menjadi merge commit
@Test func resetKeepsABackup()                // isi lama terbaca dari refs/nail/cadangan/T01-develop-1, termasuk file baru
@Test func forwardMovesOnlyACleanTarget()     // wrongBranch("lain"), uncommitted(["a.txt"]), diverged; pada ketiganya HEAD dan isi file tidak berubah
@Test func dirtyDocumentsDoNotBlock()         // hanya docs/ai/ yang berubah: fastForward berhasil
```

- [ ] **Step 2:** `scripts/test.sh --filter GitRepositoryTests`. Expected: gagal dibangun.
- [ ] **Step 3:** Buat `GitRepository.swift`. `fastForward` memakai `git merge --ff-only` di `root` setelah memeriksa branch dan isi folder.
- [ ] **Step 4:** Jalankan lagi. Expected: PASS.
- [ ] **Step 5:** Commit `Add the git operations tickets need`.

### Task 3: Sandbox

**Files:**
- Create: `Sources/NailCore/Project/Sandbox.swift`
- Test: `Tests/NailCoreTests/SandboxTests.swift`

**Interfaces:**
- Consumes: `ManagedProcess`.
- Produces:

```swift
public struct SandboxLimits: Sendable, Equatable {
    public var worktree: URL
    public var gitDirectory: URL        // `.git` project; hanya dibaca
    public var cache: URL
    public var toolFolders: [URL]
    public var sites: [String]
    /// Isi `--settings` untuk Claude.
    public var claudeSettings: String { get }
    /// npm_config_cache, PUB_CACHE, dan sejenisnya, semuanya di bawah `cache`.
    public var environment: [String: String] { get }
}
public enum SandboxNetwork: Sendable { case local, open }
#if os(macOS)
public func runSandboxed(_ command: String, limits: SandboxLimits, network: SandboxNetwork,
                         environment: [String: String], timeout: Duration?) async -> ProcessResult
public func sandboxedProcess(_ command: String, limits: SandboxLimits, network: SandboxNetwork,
                             environment: [String: String]) -> ManagedProcess
#endif
```

`claudeSettings` berisi tepat: `enabled`, `failIfUnavailable`, dan `autoAllowBashIfSandboxed` true; `allowUnsandboxedCommands` false; `filesystem.allowWrite` [worktree, cache]; `denyWrite` [gitDirectory]; `denyRead` ["~/"]; `allowRead` [worktree, gitDirectory, cache, `~/.gitconfig`, toolFolders]; `network.allowedDomains` sites; `network.allowLocalBinding` true. Perintah Nail berjalan lewat `/bin/zsh -lc` di dalam `sandbox-exec`. Path di profil Seatbelt di-escape dan symlink-nya diselesaikan dulu.

- [ ] **Step 1: Tulis tes yang gagal**

```swift
@Test func claudeSettingsAreStrict() throws   // membaca JSON-nya dan mencocokkan setiap nilai di atas
@Test func commandsStayInside() async         // di "~/.nail-tes-…/Application Support/wt":
//  berhasil: tulis di worktree, tulis di cache, git status, server di 127.0.0.1
//  gagal: tulis home, tulis worktree lain, tulis .git, baca file lain di home, baca .env project, git commit
@Test func onlyOpenNetworkLeavesTheMac() async // server tes di 127.0.0.1 terjangkau di keduanya; `.local` menolak alamat non-lokal
@Test func quotesInPathsDoNotEscapeTheProfile() async // folder bernama `a") (allow default) ("`
```

- [ ] **Step 2:** `scripts/test.sh --filter SandboxTests`. Expected: gagal dibangun.
- [ ] **Step 3:** Buat `Sandbox.swift`. Tes jaringan `.local` memakai alamat IP yang tidak dirutekan (`192.0.2.1`) dan memeriksa bahwa penolakannya langsung ("Operation not permitted"), bukan habis waktu.
- [ ] **Step 4:** Jalankan lagi. Expected: PASS, dan tidak ada folder `~/.nail-tes-*` yang tertinggal.
- [ ] **Step 5:** Commit `Keep agent and project commands inside a sandbox`.

### Task 4: Profil project dan penyimpanan

**Files:**
- Create: `Sources/NailCore/Project/ProjectProfile.swift`
- Modify: `Sources/NailStore/Schema.swift`, `Sources/NailStore/NailDatabase.swift`
- Test: `Tests/NailCoreTests/ProjectProfileTests.swift`, `Tests/NailStoreTests/NailDatabaseTests.swift`

**Interfaces:**
- Consumes: `ProcessMark`.
- Produces:

```swift
public struct ProjectProfile: Codable, Equatable, Sendable {
    public var setup: String, test: String, run: String     // kosong berarti tidak ada
    public var sites: [String]
    public var copiedFiles: [String]                        // relatif terhadap project
    public var toolFolders: [String]
    public var testPatterns: [String]                       // glob
    public var testsOneByOne: Bool
    public static func guess(at root: URL) -> ProjectProfile
    public func isTestFile(_ path: String) -> Bool
    public mutating func allow(site: String) -> Bool         // false kalau bukan nama host yang sah
    public func issue(copying path: String, in root: URL) -> String?
}
extension NailDatabase {
    public func profile(for path: String) throws -> ProjectProfile?
    public func save(_ profile: ProjectProfile, for path: String) throws
    public func processes() throws -> [ProcessMark]
    public func remember(_ mark: ProcessMark) throws
    public func forget(_ mark: ProcessMark) throws
}
```

Migrasi `v3` membuat tabel `profile (path TEXT PRIMARY KEY, body BLOB NOT NULL)` dan `process (pid, startedAt)`.

Tebakan:

| Penanda | setup | test | run | sites | Tambahan |
|---|---|---|---|---|---|
| `package-lock.json` | `npm ci` | `npm test` kalau ada `scripts.test` | `npm run dev`, atau `npm start` | `registry.npmjs.org` | `pnpm-lock.yaml` dan `yarn.lock` memakai alatnya masing-masing |
| `pubspec.yaml` | `flutter pub get` | `flutter test` | `flutter run -d web-server --web-port $PORT` | `pub.dev`, `storage.googleapis.com` | `toolFolders` dari letak `flutter` |
| `Package.swift` | `swift package resolve` | `swift test --disable-sandbox` | kosong | `github.com` | SwiftPM memakai sandbox sendiri yang tidak bisa bersarang |

Pola tes awal: `**/*.test.*`, `**/*.spec.*`, `**/__tests__/**`, `test/**`, `tests/**`, `Tests/**`, `**/*_test.*`. Placeholder npm "no test specified" dianggap tidak ada tes.

- [ ] **Step 1: Tulis tes yang gagal:** `guessesNodeFlutterAndSwift`, `placeholderNpmTestMeansNoTests`, `unknownProjectStaysEmpty`, `testPatternsMatchNestedFiles` (`Tests/A/BTests.swift` ya, `src/latest.ts` tidak), `sitesMustBeHostNames` (`example.com` ya; `https://a.com/x`, `*`, `*.com`, dan string kosong tidak), `copiedFilesStayInTheProject` (`../rahasia` dan symlink ke luar ditolak). Di store: `profileSurvivesReopening`, `versionTwoDatabaseOpens` (pekerjaan dan project v2 utuh), `processesAreForgotten`.
- [ ] **Step 2:** `scripts/test.sh --filter "ProjectProfileTests|NailDatabaseTests"`. Expected: gagal dibangun.
- [ ] **Step 3:** Buat profil, migrasi, dan fungsi database.
- [ ] **Step 4:** Jalankan lagi, lalu tes lengkap. Expected: PASS.
- [ ] **Step 5:** Commit `Remember how each project is set up and tested`.

### Task 5: Mesin status

**Files:**
- Create: `Sources/NailCore/JobOperations.swift`
- Modify: `Package.swift`, `Job.swift`, `JobMachine.swift`, `Ticket.swift`, `ProjectFolder.swift`, `Presentation.swift`, dan `switch` yang terdampak di `NailApp`
- Test: `JobMachineTests.swift`, `ProjectTests.swift`, `TicketTests.swift`, `Tests/NailCloudTests/CloudRowsTests.swift`

**Interfaces (Produces):**

```swift
public enum JobPhase { case active, readyToMerge, merging, merged, completed }
public struct TestRun: Codable, Hashable, Sendable { public let command: String?; public let passed: Bool; public let output: String }
public struct TicketGit: Codable, Hashable, Sendable { public var branch: String; public var base: String; public var stageStarts: [String: String]; public var head: String? }
public struct JobGit: Codable, Hashable, Sendable { public var target: String; public var base: String; public var branch: String }

// Ticket: public var git: TicketGit?, tests: TestRun?, suggestions: [String]?, changes: [FileChange]?
// Job:    public internal(set) var git: JobGit?
public enum TurnMode: Equatable, Sendable { case start, resume, restart }

// OwnerReason: + .mergeFailed(String), .noChanges
// JobEffect:   .runTicketStage(ticketID:stageID:mode: TurnMode = .start), .mergeToMain
// JobEvent baru:
case ticketContinued(ticketID: String)
case ticketMergeFailed(ticketID: String, String)
case quotaResumed
case mergeFinished
case mergeStopped(String)        // kembali ke .readyToMerge; alasannya disimpan di Job.mergeProblem
case mergeConflicted             // membuat ticket "Selesaikan bentrok dengan <target>"
```

Aturan:
- `folderIssue` hanya menolak dokumen yang `canRunCommands` dan agent yang belum tersambung, di semua tahap. Penghalang `folder` di `Job.approved`, `startTickets`, dan `reviewConfirmed` dihapus. `isPlanSaved` tetap berarti rencana menunggu persetujuan.
- `mergeConfirmed` memindahkan fase ke `.merging`; `.merged` hanya dari `mergeFinished`.
- `ticketRetried` pada ticket yang sudah lulus tetapi belum digabung menghasilkan `.mergeTicket`, bukan Develop.
- `ticketRetried` memakai `.restart`, `ticketContinued` memakai `.resume`.
- Satu ticket kena kuota: ticket lain yang antre pada agent yang sama ikut `.waitingQuota`, dan ticket yang baru siap juga. Yang sedang berjalan dibiarkan. `quotaResumed` menjadwalkan semuanya lagi.
- `workFinished` tanpa perubahan menjadi `.noChanges`, kecuali `findings` tidak kosong.

- [ ] **Step 1: Tulis tes yang gagal**

```swift
@Test func mergedOnlyAfterGitSaysSo()             // mergeConfirmed == [.mergeToMain], phase .merging; mergeFinished -> .merged
@Test func stoppedMergeCanBeTriedAgain()          // mergeStopped("x") -> .readyToMerge, mergeProblem == "x"
@Test func conflictWithTargetBecomesATicket()     // ticket baru dijadwalkan; phase .active; combinedTests nil sampai tes diulang
@Test func retryOfAPassedTicketOnlyMerges()       // effects == [.mergeTicket(ticketID: "T01")]
@Test func quotaHoldsTheOtherTickets()            // T01 kuota, T02 antre -> waitingQuota; T03 berjalan tetap; quotaResumed menjadwalkan T01 dan T02
@Test func quotaOfOneAgentLeavesOthersAlone()
@Test func emptyWorkNeedsTheOwner()               // tanpa findings .noChanges; dengan findings lanjut ke test
@Test func continueAndRetryDiffer()               // .resume dan .restart
@Test func jobsSavedBeforeDevelopStillOpen() throws // fixture JSON pekerjaan dari versi sekarang, tanpa field baru
@Test func onlyBugWorkflowStaysClosed()           // folderIssue == nil: [true, false, true, true]
@Test func codeNeverLeavesTheMac()                // CloudRows dari ticket berisi diff, keluaran, dan path unik: tidak satu pun muncul
```

Fixture dibuat dari `realJob` sebelum kode diubah, disimpan di `Tests/NailCoreTests/Fixtures/pekerjaan-sebelum-develop.json`.

- [ ] **Step 2:** `scripts/test.sh --filter "JobMachineTests|ProjectTests|TicketTests|CloudRowsTests"`. Expected: tes baru gagal.
- [ ] **Step 3:** Ubah mesinnya dan pindahkan `JobOperations`. Tes lama `mergeConfirmed` di `JobMachineTests`, `JobRunnerTests`, dan `MoodTests` disesuaikan dengan `mergeFinished`.
- [ ] **Step 4:** Tes lengkap. Expected: PASS.
- [ ] **Step 5:** Commit `Teach the job machine about real merges, quota and retries`.

### Task 6: Claude mengerjakan ticket

**Files:**
- Modify: `Agent.swift`, `Claude/ClaudeAdapter.swift`, `ClaudeCommand.swift`, `ClaudeReader.swift`, `Demo/FakeAdapter.swift`, `Demo/DemoData.swift`, dan pemakai izin di `JobRunner.swift` serta `NailApp` (hanya menyesuaikan tipe; perilakunya di Task 8 dan 10)
- Create: `Sources/NailCore/Claude/ClaudePermission.swift`, `Resources/skills/{develop,test,review,catat}/SKILL.md`
- Test: `Tests/NailCoreTests/ClaudeTests.swift`, `Tests/NailCoreTests/ClaudePermissionTests.swift`

**Interfaces:**
- Consumes: `ManagedProcess`, `SandboxLimits`, fixture `izin-claude.jsonl`.
- Produces:

```swift
public struct Workplace: Sendable { public let limits: SandboxLimits; public let environment: [String: String]; public let changes: String; public let changedTests: [String] }
// AgentRequest: + workplace: Workplace? = nil   (nil untuk tahap depan)
// AgentEvent.permission(id:command:) menjadi .permission(id: UUID, PermissionAsk)
public enum PermissionAsk: Codable, Hashable, Sendable { case command(String), site(String); public var text: String { get } }
// PendingPermission.command: String menjadi ask: PermissionAsk
// AgentResult.verdict(passed:report:findings:suggestions: [String] = [])
// AgentEvent: + .process(ProcessMark)
enum ClaudePermission {
    struct Request { let id: String; let tool: String; let input: [String: JSONValue] }
    static func parse(_ line: Data) -> Request?
    enum Reply { case ask(PermissionAsk), allow, deny(String) }
    static func reply(to request: Request, sites: [String]) -> Reply
    static func response(_ request: Request, allow: Bool, message: String) -> Data
}
public enum ClaudeProbe { public static func check(_ adapter: ClaudeAdapter, in folder: URL) async -> String? }   // nil kalau cocok
```

Aturan `reply`: `SandboxNetworkAccess` dengan host yang sah menjadi `.ask(.site(host))`, atau `.allow` kalau sudah ada di `sites`. Semua yang lain `.deny("Di luar batas ticket ini.")`.

Opsi untuk ticket: `--input-format stream-json --output-format stream-json --verbose --permission-prompt-tool stdio --permission-mode acceptEdits --safe-mode --strict-mcp-config --no-session-persistence --settings <claudeSettings>`. Alatnya: Develop `Read,Glob,Grep,WebSearch,Bash,Edit,Write`; Cek dengan `canRunCommands` sama; Cek tanpa itu `Read,Glob,Grep`. Folder kerja adalah `limits.worktree`. Batas giliran 60 menit, dan waktunya berhenti selama menunggu izin.

Bentuk hasil:
- Develop: `{summary}`, dikirim sebagai `.text(summary)` lalu `.finished(.work(changedFiles: []))`. Daftar filenya datang dari git.
- Test: `{criteria: [{text, met, proof}], findings: [string]}`. `passed` = semua `met` dan `findings` kosong. Kriteria yang ada di ticket tetapi tidak dinilai dihitung tidak terpenuhi.
- Review: `{findings: [{file, line, text, mustFix}]}`. `mustFix` masuk `findings`, sisanya `suggestions`.

Isi skill, masing-masing paling banyak 40 baris:
- **develop:** baca ticket dan aturan dulu, ubah hanya yang perlu, perbaiki semua temuan, jangan melemahkan tes, jangan commit, jangan membuat dokumen yang tidak diminta. Kalau ada tanda bentrok, pertahankan maksud kedua sisi.
- **test:** satu tes per kriteria yang belum tercakup, lewat perilaku dan bukan detail kode; hanya file tes; kesalahan kode dilaporkan sebagai temuan.
- **review:** wajib diperbaiki hanya untuk salah perilaku, celah keamanan, data hilang, atau tes yang dilemahkan; sebut file dan barisnya; gaya penulisan adalah saran.
- **catat:** keputusan dan akibatnya, yang masih terbuka, dan cara menjalankan hasilnya; paling banyak satu halaman.

- [ ] **Step 1: Tulis tes yang gagal**

```swift
@Test func recordedRequestsAreUnderstood() throws          // dari izin-claude.jsonl: Bash, Write, SandboxNetworkAccess
@Test func onlyNewSitesReachTheOwner()                     // site baru .ask; site di profil .allow; Write, Read, Bash, alat asing .deny
@Test func answersEchoTheRequest() throws                  // request_id sama; allow membawa updatedInput; deny membawa message
@Test func ticketRunsInItsWorktreeWithStrictSettings()     // FakeClaude mencatat pwd dan argumen; tidak ada "dangerously"
@Test func frontStagesKeepTheirArguments()                 // argumen tahap depan sama persis dengan sebelumnya
@Test func reviewerCannotRunCommandsOrEdit()
@Test func reviewerNeverSeesTheDevelopTalk()               // prompt Review berisi diff dan ticket, tanpa log Develop
@Test func unratedCriterionFailsTheTest()
@Test func suggestionsDoNotFailTheReview()
@Test func turnLimitIgnoresWaitingForTheOwner() async      // batas 300 ms, izin dijawab setelah 600 ms: tetap selesai
@Test func answeringAFinishedRunIsHarmless() async
```

- [ ] **Step 2:** `scripts/test.sh --filter "ClaudeTests|ClaudePermissionTests"`. Expected: tes baru gagal.
- [ ] **Step 3:** Ubah adapter. Id izin disimpan di actor milik adapter: `UUID` ke proses dan `request_id`, dan dihapus saat proses selesai.
- [ ] **Step 4:** Tulis keempat skill. Tambahkan pemeriksaan di `ProjectCheck` bahwa sembilan skill terpasang.
- [ ] **Step 5:** Tes lengkap. Expected: PASS.
- [ ] **Step 6:** Commit `Let Claude develop, test and review a ticket`.

### Task 7: Operasi project

**Files:**
- Create: `Sources/NailCore/Project/ProjectOperations.swift`
- Modify: `JobOperations.swift`
- Test: `Tests/NailCoreTests/ProjectOperationsTests.swift`

**Interfaces:**
- Consumes: `GitRepository`, `ProjectProfile`, `runSandboxed`, `Workplace`, tipe dari Task 5.
- Produces:

```swift
public struct TurnResult: Sendable { public let git: TicketGit; public let changes: [FileChange]; public let notes: [String] }
public enum TicketMerge: Sendable { case merged, conflicted, failed(String) }
public enum FinalMerge: Sendable { case merged, stopped(String), conflicted, testsFailed(CombinedTests) }
public enum Recovery: Sendable { case ticketMerged(String), mergedToMain }

public protocol JobOperations: Sendable {
    func prepare(_ job: Job) async -> Result<JobGit?, AgentFailure>
    func openTurn(_ ticket: Ticket, stage: Stage, job: Job, mode: TurnMode) async -> Result<(TicketGit, Workplace)?, AgentFailure>
    func closeTurn(_ ticket: Ticket, stage: Stage, job: Job) async -> Result<TurnResult?, AgentFailure>
    func runTests(_ ticket: Ticket, job: Job) async -> TestRun?
    func mergeTicket(_ ticketID: String, job: Job) async -> TicketMerge
    func runCombinedTests(job: Job) async -> CombinedTests
    func mergeToMain(job: Job) async -> FinalMerge
    func recover(_ job: Job) async -> [Recovery]
    func launch(_ job: Job) async -> Result<LaunchedApp, AgentFailure>
    func allow(site: String) async
}
public final class LaunchedApp: Sendable { public var lines: AsyncStream<String> { get }; public var address: AsyncStream<URL> { get }; public func stop() }

public struct ProjectOperations: JobOperations {
    public init(root: URL, worktrees: URL, cache: URL, documents: @escaping @Sendable () -> String?,
                profile: @escaping @Sendable () async -> ProjectProfile, saveProfile: @escaping @Sendable (ProjectProfile) async -> Void,
                remember: @escaping @Sendable (ProcessMark, Bool) async -> Void)
    public func tryProfile(_ profile: ProjectProfile) async -> (setup: TestRun?, tests: TestRun?)
}
```

Protocol memiliki implementasi bawaan yang tidak melakukan apa-apa, sehingga `FakeOperations` tetap kecil. `documents` memberi folder dokumen pekerjaan untuk `inbox`.

Susunan: `worktrees/<job id>/pekerjaan` untuk branch pekerjaan, dan `worktrees/<job id>/T01` untuk ticket. Branch: `nail/<slug judul>` (ditambah `-2` kalau sudah ada) dan `nail/<slug>-T01`. Operasi yang mengubah repo memakai satu `AgentSlots(limit: 1)` per root; actor saja tidak cukup karena berselang-seling di setiap `await`. `testsOneByOne` memakai antrean kedua. `PORT` dipilih dari port bebas saat giliran dibuka.

- [ ] **Step 1: Tulis tes yang gagal** dengan repo sementara dan "agent" berupa penulisan file langsung:

```swift
@Test func twoTicketsMergeWithoutTouchingTheProject()   // folder project byte-identik sampai mergeToMain
@Test func dependentTicketStartsFromMergedWork()
@Test func copiedSecretsAreNeverCommitted()             // .env disalin, tidak ada di .gitignore: tidak di commit mana pun
@Test func newNotesGoToTheInbox()                       // catatan.md dipindah; README.md, file yang disebut ticket, dan symlink tidak
@Test func symlinksAreNotFollowed()                     // symlink rahasia.md -> file luar: isinya tidak muncul di docs/ai/inbox
@Test func testerCannotChangeProductCode()              // src/a.js dikembalikan, tests/a.test.js dipertahankan, notes menyebutnya
@Test func conflictIsHandedBackOnce()                   // conflicted; giliran resume Develop berisi tanda bentrok; setelah diperbaiki merged
@Test func leftoverMarkersStopTheTurn()
@Test func restartGoesBackAndKeepsABackup()
@Test func failingTestsReportTheirOutput()              // TestRun.output berisi baris akhir; CombinedTests.summary tidak
@Test func targetThatMovedIsMergedAndTestedFirst()
@Test func movedTargetThatBreaksTestsStops()            // testsFailed; branch tujuan tidak berubah
@Test func wrongBranchOrDirtyFolderStopsTheMerge()      // stopped; HEAD, index, dan file pemilik tidak berubah
@Test func recoveryNoticesFinishedMerges()              // mati setelah git merge sebelum event: ticketMerged dan mergedToMain
@Test func halfMergedWorktreeIsCleanedUp()
@Test func setupRunsOncePerWorktree()
@Test func launchedAppStopsWithItsChildren()
```

- [ ] **Step 2:** `scripts/test.sh --filter ProjectOperationsTests`. Expected: gagal dibangun.
- [ ] **Step 3:** Buat `ProjectOperations`. Urutan `closeTurn`: periksa tanda bentrok, kembalikan perubahan di luar file tes (khusus Cek), pindahkan dokumen nyasar, lalu commit `T01 Judul: <tahap>`. Batas perintah tes dan pasang 15 menit. Setelah lulus dan digabung, worktree ticket dihapus; branch dihapus setelah `mergeToMain`.
- [ ] **Step 4:** Tes lengkap. Expected: PASS.
- [ ] **Step 5:** Commit `Work on tickets in their own worktrees`.

### Task 8: Menjalankan beberapa ticket

**Files:**
- Modify: `Sources/NailCore/JobRunner.swift`, `JobStore.swift` (`SavedJob`)
- Test: `Tests/NailCoreTests/JobRunnerTests.swift`, `Tests/NailCoreTests/JobPartsTests.swift`

**Interfaces:**
- Consumes: `JobOperations`, event dari Task 5, `PermissionAsk`.
- Produces: `JobRunner.recover() async`, `JobRunner.launched: LaunchedApp?`, `JobRunner.launch() async -> String?`, `JobRunner.stopLaunched()`.

Urutan satu giliran ticket: ambil jatah → `openTurn` → `adapter.run` → `closeTurn` → untuk Cek dengan `canRunCommands`, `runTests` → kirim event → lepas jatah. Tes yang gagal membuat hasilnya tidak lulus, dengan temuan "Perintah tes gagal." ditambah 100 baris terakhir keluarannya.

- [ ] **Step 1: Tulis tes yang gagal**

```swift
@Test func waitingForPermissionFreesTheSlot() async     // batas 1: T01 menunggu izin, T02 selesai; T01 lanjut setelah dijawab dan dapat jatah
@Test func lateAnswersDoNotLeakSlots() async            // hentikan ticket saat menunggu izin, lalu jawab: jatah tetap 1, tidak crash
@Test func alwaysRemembersTheSite() async               // .always memanggil operations.allow(site:), .once tidak
@Test func ownTestsDecideTheResult() async              // agent bilang lulus, runTests gagal: kembali ke Develop dengan temuan
@Test func threeFailuresAskTheOwner() async
@Test func mergesRunOneAtATime() async
@Test func reopeningMarksRunningTicketsInterrupted() throws // running, antre jatah, dan menunggu izin -> .needsOwner(.interrupted); yang menunggu ticket lain tetap antre
@Test func recoveryFinishesInterruptedMerges() async    // ticketMerged dan mergedToMain dari operations.recover
@Test func interruptedCombinedTestsRunAgain() async     // semua ticket merged, combinedTests nil: recover() menjalankannya
@Test func failureOutsideTheAgentIsShown() async        // openTurn gagal: ticket Butuh Anda, jatah dilepas
```

- [ ] **Step 2:** `scripts/test.sh --filter "JobRunnerTests|JobPartsTests"`. Expected: tes baru gagal.
- [ ] **Step 3:** Ubah `JobRunner`. Pindahkan giliran ticket ke `Sources/NailCore/JobRunner+Tickets.swift` supaya file utamanya tidak bertambah besar. Setiap run mencatat apakah sedang memegang jatah, dan hanya melepas yang dipegang.
- [ ] **Step 4:** Ulangi tes dengan `--filter JobRunnerTests` 20 kali. Expected: PASS semua, tanpa kegagalan sesekali.
- [ ] **Step 5:** Tes lengkap, lalu commit `Run tickets in parallel and pick up after a restart`.

### Task 9: Menyiapkan dan memulai

**Files:**
- Create: `Sources/NailApp/AppDevelop.swift`, `Sources/NailApp/Views/ProjectSetupCard.swift`
- Modify: `AppModel.swift`, `AppProjects.swift`, `AppFeatures.swift`, `Job.swift` (`folder` bisa dipindah), `NewJobSheet.swift`, `JobView.swift`, `Presentation.swift`, `Snapshots.swift`, `ProjectCheck.swift`

**Interfaces:**
- Consumes: `ProjectOperations`, `NailDatabase.profile`, `GitIssue`, `ClaudeProbe`.
- Produces: `AppModel.readiness(of: JobRunner) async -> Readiness`, `AppModel.begin(_:)`, `AppModel.saveProfile(_:for:)`, `AppModel.moveJob(_:to: URL) -> String?`.

```swift
enum Readiness: Equatable { case ready(warning: String?), needsGit([String]), folderIssue(GitIssue), folderTooWide, needsProfile(ProjectProfile), claudeChanged(String) }
```

- [ ] **Step 1: Tunjukkan gambar ke pemilik** untuk kartu "Siapkan project" dan tab Perubahan (Task 10), masing-masing 2 sampai 3 pilihan dalam gaya Nail. **Berhenti sampai pemilik memilih.**
- [ ] **Step 2: Tulis pemeriksaan yang gagal** di `ProjectCheck.offline`, dengan agent contoh yang menulis file:
  - project tanpa git: daftar file tampil, dan tidak ada `.git` sebelum disetujui;
  - pekerjaan di `~/Documents` atau folder tanpa akar git tidak bisa dimulai; "Pindahkan ke folder lain" menyalin dokumennya, dan file lama byte-identik;
  - pekerjaan yang ticketnya sudah dimulai tidak bisa dipindah;
  - "Coba dulu" dengan tes yang sudah gagal menampilkan "Tes project ini sudah gagal sebelum ada perubahan.";
  - perubahan pemilik yang belum di-commit menampilkan peringatan, tetapi tidak menghalangi;
  - jadwal untuk pekerjaan yang belum siap tidak memulai agent dan memberi tahu pemilik;
  - proses tertinggal yang tercatat dihentikan saat Nail dibuka.
- [ ] **Step 3:** `scripts/make-app.sh`, lalu `build/Nail.app/Contents/MacOS/NailApp --features-verify`. Expected: pemeriksaan baru GAGAL.
- [ ] **Step 4:** Bangun kartu dan tindakannya. Teks tombol rencana: "Setujui dan mulai", dengan keterangan "3 ticket, paling banyak 3 agent bersamaan. Memakai kuota langganan Claude Anda." Pekerjaan yang sudah "Rencana tersimpan" mendapat tombol yang sama. Teks `savedRow` dan `NewJobSheet` yang menyebut "berhenti di rencana ticket" diganti.
- [ ] **Step 5:** `ClaudeProbe` berjalan sekali per versi Claude, sebelum ticket pertama. Kalau tidak cocok: "Claude Code versi <x> belum dikenali Nail. Develop tidak dimulai."
- [ ] **Step 6:** Ulangi Step 3. Expected: 0 GAGAL. Lihat foto layarnya, terang dan gelap.
- [ ] **Step 7:** Commit `Set up a project before its first ticket`.

### Task 10: Mengikuti, mencoba, dan menggabung

**Files:**
- Create: `Sources/NailApp/Views/TicketChangesView.swift`, `Sources/NailApp/Views/MergeCard.swift`
- Modify: `TicketDetailView.swift`, `CrewView.swift`, `TryOutView.swift`, `JobView.swift`, `AttentionView.swift`, `Kit/PermissionBanner.swift`, `AppFeatures.swift`, `Snapshots.swift`, `ProjectCheck.swift`

- [ ] **Step 1: Tulis pemeriksaan yang gagal** di `ProjectCheck.offline`: satu pekerjaan dengan dua ticket paralel sampai "Selesai"; tombol yang tampil di tiap keadaan sesuai tabel; dan folder project baru berubah setelah Gabung.

| Keadaan | Teks | Tombol |
|---|---|---|
| Izin situs | "T01 ingin membuka situs ini." beserta nama situsnya | Izinkan sekali, Izinkan untuk project ini, Tolak |
| Terhenti | "Nail ditutup saat ticket ini berjalan. Hasilnya masih ada." | Lanjutkan, Ulangi tahap |
| Kuota | "Kuota Claude habis. 3 ticket menunggu." | Lanjutkan semua, Jadwalkan |
| Tanpa tes | "tanpa tes otomatis" sebagai label | |
| Siap digabung | "3 ticket, 14 file ke main." | Gabung |
| Terhalang | Alasan dari `mergeProblem` | Coba lagi |
| Sedang menggabung | "Menggabung ke main…" | tidak ada |

- [ ] **Step 2:** `scripts/make-app.sh` dan `--features-verify`. Expected: pemeriksaan baru GAGAL.
- [ ] **Step 3: Detail ticket.** Tab Aktivitas dan Perubahan sesuai pilihan pemilik di Task 9. Diff lebih dari 2.000 baris dipotong per file dengan keterangan. Hasil tes menampilkan perintah dan keluarannya. "Saran" terpisah dari "Temuan".
- [ ] **Step 4: Coba.** "Jalankan app" memanggil `runner.launch()`, menampilkan alamat dan log, lalu berubah menjadi "Hentikan". App berhenti saat Puas ditekan dan saat `quit()`. Teks "Mode demo" hanya untuk pekerjaan contoh.
- [ ] **Step 5: Gabung.** `MergeCard` memakai tabel di atas. Jadwal mendukung "Lanjutkan semua" setelah kuota habis.
- [ ] **Step 6:** Perbarui pemeriksaan lama di `ProjectCheck` yang mengharapkan pekerjaan berhenti di rencana. Rencana yang menunggu persetujuan sekarang masuk Butuh Anda.
- [ ] **Step 7:** Foto layar `ticket-perubahan`, `ticket-izin-situs`, `ticket-terhenti`, `coba-berjalan`, dan `gabung-terhalang`, terang dan gelap, lebar dan sempit. Lihat hasilnya: tidak ada teks terpotong atau bertumpuk.
- [ ] **Step 8:** Tes lengkap, lalu `--features-verify` dan `--snapshot` bersamaan. Expected: PASS, 0 GAGAL.
- [ ] **Step 9:** Commit `Follow, try and merge real tickets`.

### Task 11: Uji akhir dan pemasangan

Dikerjakan pengendali bersama pemilik, bukan subagent.

- [x] **Step 1:** Buat project Node kecil di luar repo Nail, dengan satu tes. Buka Nail dengan `--data <folder baru>`.
- [x] **Step 2:** Beri tahu pemilik bahwa langkah ini memakai kuota Claude, lalu setelah diizinkan jalankan "Fitur baru" dengan minimal dua ticket paralel sampai tergabung. Periksa dengan git: branch `main` hanya maju saat Gabung, dan tidak ada dokumen AI di luar `docs/ai/`.
- [x] **Step 3:** Jalankan "Perubahan kecil" sampai tergabung. Di tengahnya, matikan Nail secara paksa, buka lagi, dan pakai Lanjutkan. Periksa bahwa tidak ada proses tertinggal.
- [x] **Step 4:** Tambahkan flag `--develop-verify <folder>` yang mengulang Step 2 dengan model kecil, untuk dipakai saat versi Claude berganti. Perbarui spec bagian 5 dan rancangan awal bagian 5, 8, dan 9 sesuai hasil akhirnya.
- [ ] **Step 5:** Tinjau seluruh branch, terutama Task 2, 3, 6, dan 7. Lalu tes lengkap. Expected: PASS.
- [ ] **Step 6:** Laporkan hasilnya. Setelah pemilik mengizinkan: tutup Nail, cadangkan `~/Library/Application Support/com.julianreza.nail` ke folder baru bertanggal, pasang versi baru, dan pastikan dua pekerjaan pemilik terbuka.

**Kembali ke versi lama:** versi sekarang menolak database `v3`. Tutup Nail dan pakai cadangan dari Step 6. Branch `nail/*` dan worktree boleh dibiarkan.

## Batas yang diketahui

- Alur "Perbaiki bug" tetap tertutup, dan `RULES.md` belum bisa diperbarui dari Catat.
- Hook dan pemeriksaan pre-commit project tidak berjalan. Yang penting perlu masuk ke perintah tes.
- Skrip pemasangan paket bisa mengirim isi worktree ke internet, karena `sandbox-exec` tidak bisa menyaring nama situs.
- Submodule dan Git LFS belum didukung. LFS memakai filter git, dan tidak diuji.
- Simulator iOS dan emulator Android kemungkinan tidak bisa dipakai dari dalam sandbox, dan tidak diuji.
- Kode project bisa membaca argumen dan lingkungan program lain milik Anda, dan bisa mengirimkannya selama jaringannya terbuka. Nama file yang berubah di folder rumah juga terlihat lewat pemberitahuan sistem.
- Server yang dinyalakan agent lewat ruby, perl, atau nc bawaan macOS bisa tertinggal kalau melepaskan diri dari prosesnya.
- Data sistem yang boleh dibaca semua program, misalnya `/etc` dan `/opt/homebrew/var`, juga terbaca. Folder sementara dipakai bersama program lain.
- App yang dijalankan di Coba dan membuka port untuk semua alamat bisa terlihat di jaringan lokal.
- `~/.npmrc` tidak terbaca, jadi registry pribadi gagal.
- Gabung menunggu sampai folder project tidak punya perubahan yang belum di-commit.
