# SQLite di Mac Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Project, pekerjaan, dan alur Nail tersimpan di `nail.sqlite`; pekerjaan lama ikut pindah dari JSON tanpa ada yang hilang.

**Architecture:** Target baru `NailStore` membungkus GRDB di balik `NailDatabase`. `NailCore` tetap tanpa pustaka luar dan hanya memecah atau menyusun `SavedJob`. `JobStore` menjadi pembaca JSON lama. `AppModel` memakai `NailDatabase` di tempat `JobStore`.

**Tech Stack:** Swift 6.2, GRDB 7.12.1, SwiftUI, Swift Testing.

**Spec:** `docs/superpowers/specs/2026-12-26-supabase-hp-android-design.md`, bagian 6, 11, 13 (tahap 1), dan 14.

**Tidak termasuk:** Supabase, login, dan app Android. Tabel antrean unggah dibuat di tahap 2 dan tabel keputusan di tahap 4, lewat migrasi baru, karena belum ada yang memakainya sekarang. Jadwal tetap tidak disimpan.

## Global Constraints

- `NailCore` tanpa dependency pihak ketiga, dan tesnya tetap bisa berjalan di Linux. GRDB, `NailStore`, dan `NailStoreTests` berada di blok `#if os(macOS)` di `Package.swift`.
- GRDB dikunci dengan `exact: "7.12.1"`; `Package.resolved` ikut di-commit.
- File: `~/Library/Application Support/com.julianreza.nail/nail.sqlite`, di folder berizin `0700`.
- File JSON lama tidak pernah dihapus. Setelah pindah, file berada di `cadangan-json/`.
- Tes dan pemeriksaan tidak menyentuh `~/Library/Application Support/com.julianreza.nail/`. App dijalankan dengan `--data <folder>` sampai Task 5.
- Pekerjaan contoh (`folder == nil`) tidak disimpan.
- Teks app dalam bahasa Indonesia. Commit hanya kalau pemilik mengizinkan, di branch terpisah.
- Setiap file tes baru berisi satu `@Suite struct` bernama sama dengan filenya, supaya `--filter` menemukannya. Contoh `SavedJob` memakai paling banyak satu id di `active`, karena urutan `Set` di JSON tidak tetap.
- Jangan menjalankan dua `swift build` atau `swift test` bersamaan di folder yang sama; keduanya memakai kunci `.build` yang sama. Pakai `--filter` selama mengerjakan satu task, lalu tes lengkap di akhir task.

## Review Focus

1. Database rusak atau dibuat versi Nail yang lebih baru: Nail tidak menimpanya, memberi tahu pemilik, dan tetap terbuka. → Task 2 dan 4
2. Nail mati setelah data masuk tetapi sebelum JSON dipindah: dibuka lagi tanpa pekerjaan ganda, dan data baru tidak ditimpa JSON lama. → Task 3
3. Satu file JSON atau satu baris pekerjaan rusak: yang lain tetap terbuka, dan yang rusak tidak dihapus. → Task 2 dan 3
4. Alur bawaan diperbaiki di versi Nail berikutnya: pemilik yang hanya mengubah satu alur tetap mendapat perbaikan alur lainnya. → Task 1
5. Pemilik menghapus semua alur: setelah dibuka lagi daftarnya tetap kosong, bukan kembali ke bawaan. → Task 1 dan 4

## File Structure

| File | Tanggung jawab |
|---|---|
| `Package.swift` | Target `NailStore` dan `NailStoreTests`, GRDB |
| `Sources/NailCore/JobParts.swift` (baru) | Memecah `SavedJob` menjadi baris dan menyusunnya lagi |
| `Sources/NailCore/WorkflowChanges.swift` (baru) | Selisih pustaka alur terhadap alur bawaan |
| `Sources/NailCore/JobStore.swift` | Hanya membaca JSON lama |
| `Sources/NailStore/NailDatabase.swift` (baru) | Membuka, membaca, dan menyimpan |
| `Sources/NailStore/Schema.swift` (baru) | Migrasi GRDB |
| `Sources/NailStore/LegacyImport.swift` (baru) | Pindah dari JSON |
| `Sources/NailApp/AppProjects.swift`, `AppModel.swift`, `NailApp.swift` | Memakai `NailDatabase` |

---

### Task 1: Bentuk data di NailCore

**Files:**
- Create: `Sources/NailCore/JobParts.swift`, `Sources/NailCore/WorkflowChanges.swift`
- Modify: `Sources/NailCore/Job.swift` (penyetel internal untuk `documents`), `Sources/NailCore/JobStore.swift` (`SavedJob` memakai `var` di bagian yang dipecah)
- Test: `Tests/NailCoreTests/JobPartsTests.swift`, `Tests/NailCoreTests/WorkflowChangesTests.swift`

**Interfaces (Produces):**

```swift
public struct JobParts: Sendable {
    public struct Message: Sendable, Equatable { public let id: UUID, stageID: String, position: Int, fromOwner: Bool, text: String }
    public enum CommentKind: String, Sendable { case document, ticket, design }
    /// `body` adalah JSON dari DocComment, TicketComment, atau DesignComment. `stageID` nil untuk ticket.
    public struct Comment: Sendable, Equatable { public let id: UUID, kind: CommentKind, stageID: String?, position: Int, body: Data }
    public struct Run: Sendable, Equatable { public let id: UUID, position: Int, start: Date, end: Date?, body: Data }

    public let id: UUID, title: String, folder: String?, createdAt: Date, savedAt: Date
    /// JSON SavedJob tanpa pesan, dokumen, komentar, dan riwayat; `savedAt` di dalamnya disamakan dengan `createdAt`.
    /// Kecuali `files`: isi file yang terakhir disinkronkan tetap ada, untuk mengenali file yang diubah di luar Nail.
    public let body: Data
    public let messages: [Message], documents: [String: String], comments: [Comment], runs: [Run]
}
extension SavedJob {
    public func parts() throws -> JobParts
    public init(_ parts: JobParts) throws
}

public struct WorkflowChanges: Codable, Equatable, Sendable {
    /// Alur buatan dan alur bawaan yang isinya diubah.
    public var changed: [Workflow]
    public var deleted: [String]
    public var order: [String]
    public init(library: [Workflow], base: [Workflow])
    /// Alur di `base` yang belum dikenal `order` ditaruh di akhir.
    public func library(base: [Workflow]) -> [Workflow]
}
```

Semua JSON memakai `JSONEncoder` dengan `.sortedKeys` dan format tanggal bawaan, supaya isi yang sama tidak ditulis ulang dan tanggal tidak dibulatkan. `JobParts` memiliki `init` publik dengan semua kolomnya.

- [ ] **Step 1: Tulis tes yang gagal**

`JobPartsTests.swift` memakai pekerjaan dengan dua tahap percakapan, dokumen, satu komentar dari setiap jenis, dan satu `RunRecord` tanpa `end`:

```swift
@MainActor @Test func splitJobComesBackWhole() throws {
    let saved = try sampleSavedJob()
    let back = try SavedJob(try saved.parts())
    #expect(try sortedJSON(back) == sortedJSON(saved))
}

@MainActor @Test func bodyDoesNotRepeatTheParts() throws {
    let parts = try sampleSavedJob().parts()
    let body = String(decoding: parts.body, as: UTF8.self)
    #expect(!body.contains("isi-pesan-unik") && !body.contains("isi-dokumen-unik") && !body.contains("isi-komentar-unik"))
}

@MainActor @Test func messagesKeepTheirOrder() throws {
    let saved = try sampleSavedJob()
    let parts = try saved.parts()
    #expect(try SavedJob(parts).chats["brainstorm"]?.map(\.id) == saved.chats["brainstorm"]?.map(\.id))
    #expect(parts.messages.filter { $0.stageID == "brainstorm" }.map(\.position) == [0, 1])
}
```

`WorkflowChangesTests.swift`:

```swift
@Test func untouchedLibraryStoresNothing() {
    let changes = WorkflowChanges(library: Workflow.builtIns, base: Workflow.builtIns)
    #expect(changes.changed.isEmpty && changes.deleted.isEmpty)
}

@Test func otherBuiltInsStillGetUpdates() {
    var library = Workflow.builtIns
    library[0].name = "Fitur saya"
    let changes = WorkflowChanges(library: library, base: Workflow.builtIns)
    var newer = Workflow.builtIns
    newer[1].purpose = "Versi baru"
    let result = changes.library(base: newer)
    #expect(result[0].name == "Fitur saya" && result[1].purpose == "Versi baru")
}

@Test func deletedAndCustomWorkflowsStayThatWay() {
    let custom = Workflow(id: "alur-saya", name: "Alur saya", purpose: "", stages: Workflow.builtIns[2].stages)
    let library = [custom] + Workflow.builtIns.dropFirst()
    #expect(WorkflowChanges(library: library, base: Workflow.builtIns).library(base: Workflow.builtIns) == library)
}

@Test func emptyLibraryStaysEmpty() {
    #expect(WorkflowChanges(library: [], base: Workflow.builtIns).library(base: Workflow.builtIns).isEmpty)
}

@Test func newBuiltInAppearsAtTheEnd() {
    let changes = WorkflowChanges(library: Workflow.builtIns, base: Workflow.builtIns)
    let added = Workflow(id: "baru", name: "Baru", purpose: "", stages: Workflow.builtIns[2].stages)
    #expect(changes.library(base: Workflow.builtIns + [added]).last?.id == "baru")
}
```

- [ ] **Step 2:** `swift test --filter 'JobPartsTests|WorkflowChangesTests'` → gagal karena tipenya belum ada.
- [ ] **Step 3:** Implementasi sesuai Interfaces.
- [ ] **Step 4:** Jalankan filter yang sama, lalu `swift test` → semua lulus.
- [ ] **Step 5:** Commit: `Split saved jobs into rows and track workflow changes`

### Task 2: NailDatabase

**Files:**
- Modify: `Package.swift`, `THIRD_PARTY_NOTICES.md` (GRDB, MIT, "Copyright (C) 2015-2025 Gwendal Roué", dengan teks lisensi dari checkout GRDB)
- Create: `Sources/NailStore/NailDatabase.swift`, `Sources/NailStore/Schema.swift`
- Test: `Tests/NailStoreTests/NailDatabaseTests.swift`, `Tests/NailStoreTests/Fixtures.swift`

**Interfaces:**
- Consumes: `SavedJob.parts()`, `SavedJob(_: JobParts)`, `WorkflowChanges`
- Produces:

```swift
public final class NailDatabase: Sendable {
    public struct State: Sendable {
        public var folders: [ProjectFolder]
        public var jobs: [SavedJob]          // urut createdAt
        public var workflows: WorkflowChanges?  // nil kalau belum pernah disimpan
        public var unreadable: Int
    }
    public enum OpenError: LocalizedError { case newerVersion }  // "Data ini dibuat Nail yang lebih baru."
    public init(directory: URL) throws
    public func load() throws -> State
    public func save(_ job: SavedJob) throws
    public func save(_ folders: [ProjectFolder]) throws
    public func save(_ workflows: WorkflowChanges) throws
}
```

**Skema `v1`** (tanggal sebagai `.double` dari `timeIntervalSinceReferenceDate`, UUID sebagai teks):

| Tabel | Kolom |
|---|---|
| `project` | `path` PK, `name`, `position` |
| `job` | `id` PK, `title`, `folder`, `createdAt`, `savedAt`, `body` blob |
| `message` | PK (`jobID`, `id`), `stageID`, `position`, `fromOwner`, `text` |
| `document` | PK (`jobID`, `stageID`), `text` |
| `comment` | PK (`jobID`, `id`), `kind`, `stageID` null, `position`, `body` blob |
| `run` | PK (`jobID`, `id`), `position`, `start`, `end` null, `body` blob |
| `workflowChanges` | `id` PK selalu 1, `body` blob |

`jobID` merujuk `job` dengan `onDelete: .cascade`.

Keputusan:
- `DatabaseQueue` dengan `busyMode = .timeout(5)`, bukan WAL, supaya cadangannya cukup satu file.
- Sebelum migrasi, periksa `hasBeenSuperseded`; kalau benar, lempar `OpenError.newerVersion`.
- `save(_ job:)` berjalan dalam satu `write`: baca baris yang ada, tulis hanya yang isinya berbeda, hapus yang tidak ada lagi.
- Pekerjaan yang gagal disusun ulang dihitung di `unreadable`; barisnya dibiarkan.

- [ ] **Step 1: Tulis tes yang gagal.** `Fixtures.swift` berisi `TempFolder` dan `sampleRunner(folder:)`, yang membawa pekerjaan sampai rencana ticket dengan `FakeAdapter`, mengikuti `planned(_:)` di `ProjectTests.swift`.

```swift
@MainActor @Test func everythingSurvivesReopening() async throws {
    let state = try TempFolder(), project = try TempFolder()
    let runner = await sampleRunner(folder: project.url)
    let folder = ProjectFolder(name: "kasir", path: project.url.path)
    let changes = WorkflowChanges(library: [], base: Workflow.builtIns)
    do {
        let database = try NailDatabase(directory: state.url)
        try database.save([folder]); try database.save(runner.saved); try database.save(changes)
    }
    let loaded = try NailDatabase(directory: state.url).load()
    #expect(loaded.folders == [folder] && loaded.workflows == changes && loaded.unreadable == 0)
    let job = JobRunner(saved: try #require(loaded.jobs.first), adapters: [:], slots: AgentSlots(), operations: FakeOperations())
    #expect(job.id == runner.id && job.job.documents == runner.job.documents && job.job.tickets == runner.job.tickets)
    #expect(job.records == runner.records && job.files == runner.files)
}
```

Tes lain di file yang sama, masing-masing dengan pernyataan ini:
  - `newDatabaseHasNoWorkflows`: `load().workflows == nil`.
  - `removedCommentIsRemovedFromDisk`: simpan dengan satu `TicketComment`, hapus lewat `removeTicketComment`, simpan lagi, buka lagi → `ticketComments.isEmpty`.
  - `unchangedJobWritesNoRows`: simpan `SavedJob` yang sama dua kali; selisih `totalChangesCount` pada simpan kedua paling banyak 1 (hanya `savedAt`).
  - `brokenJobIsSkippedNotDeleted`: ubah `body` satu dari dua pekerjaan menjadi `rusak` → `jobs.count == 1`, `unreadable == 1`, dan barisnya masih ada.
  - `damagedFileIsLeftAlone`: isi `nail.sqlite` dengan teks biasa → `init` melempar, dan isi file sama persis.
  - `newerDatabaseIsRefused`: tambahkan migrasi tak dikenal `v999` ke `grdb_migrations` → `init` melempar `OpenError.newerVersion`.
  - `folderIsPrivate`: folder baru berizin `0o700`.

- [ ] **Step 2:** `swift test --filter NailDatabaseTests` → gagal.
- [ ] **Step 3:** Implementasi. Build pertama GRDB di Mac ini memakan sekitar satu menit; berikutnya hanya tambahan.
- [ ] **Step 4:** Jalankan filter yang sama, lalu `swift test` → semua lulus.
- [ ] **Step 5:** Commit bersama `Package.resolved`: `Store jobs, projects and workflows in SQLite`

### Task 3: Pindah dari JSON

**Files:**
- Create: `Sources/NailStore/LegacyImport.swift`
- Modify: `Sources/NailCore/JobStore.swift` (`load()` mengembalikan `Contents`)
- Test: `Tests/NailStoreTests/LegacyImportTests.swift`

**Interfaces:**
- Consumes: `NailDatabase`
- Produces:

```swift
// NailCore
extension JobStore {
    public struct Contents: Sendable { public var folders: [ProjectFolder], jobs: [SavedJob], unreadable: Int, readFiles: [URL] }
    public func load() -> Contents
}
// NailStore
extension NailDatabase {
    public struct ImportResult: Sendable, Equatable { public var jobs: Int, unreadable: Int }
    /// File yang rusak dihitung di setiap pemanggilan. Nil kalau tidak ada yang terbaca maupun yang rusak.
    public func importLegacy(from directory: URL) throws -> ImportResult?
}
```

Urutan:
1. Baca JSON.
2. Dalam satu `write`: masukkan project dan pekerjaan yang id-nya belum ada. Yang sudah ada di database menang. Setelah itu baca lagi; kalau ada id pekerjaan atau path project dari JSON yang tidak ditemukan, atau pekerjaannya tidak bisa disusun ulang, lempar error supaya semuanya dibatalkan.
3. Setelah transaksi selesai, pindahkan `readFiles` ke `cadangan-json/` dengan susunan folder yang sama. Kalau nama sudah terpakai, tambahkan ` 2`, ` 3`, dan seterusnya; jangan menimpa.
4. File yang rusak tetap di tempatnya dan dihitung di `unreadable`.

- [ ] **Step 1: Tulis tes yang gagal**
  - `oldJobsMoveOver`: dua pekerjaan dan satu project → `ImportResult(jobs: 2, unreadable: 0)`, isinya sama setelah dibuka, JSON ada di `cadangan-json/projects.json` dan `cadangan-json/jobs/<id>.json`, dan tidak ada lagi di tempat lama.
  - `importingAgainAddsNothing`: kembalikan JSON ke tempat lama, ubah judul pekerjaan di database, impor lagi → tetap 2 pekerjaan dan judul dari database bertahan. Kedua cadangan ada.
  - `damagedFilesStayInPlace`: satu JSON sah dan `jobs/x.json` berisi `rusak` → satu pekerjaan masuk, `unreadable == 1`, dan `jobs/x.json` masih berisi `rusak`.
  - `failedImportChangesNothing`: buat trigger SQLite yang menolak pekerjaan kedua (`RAISE(ABORT, ...)`) → impor melempar, tabel `job` dan `project` kosong, dan semua JSON masih di tempat lama.
  - `nothingToImport`: folder kosong → `nil`, dan `cadangan-json/` tidak dibuat.
- [ ] **Step 2:** `swift test --filter LegacyImportTests` → gagal.
- [ ] **Step 3:** Implementasi. Kedua `JobStore.save` masih dipakai app sampai Task 4, jadi belum dihapus.
- [ ] **Step 4:** Jalankan filter yang sama, lalu `swift test` → semua lulus.
- [ ] **Step 5:** Commit: `Move existing JSON jobs into the database`

### Task 4: Sambungkan ke app

**Files:**
- Modify: `Package.swift` (`NailApp` memakai `NailStore`), `Sources/NailApp/AppModel.swift`, `AppProjects.swift`, `NailApp.swift`, `ProjectCheck.swift`, `Views/WorkflowEditorView.swift`, `Views/NewJobSheet.swift`, `Sources/NailCore/JobStore.swift`, `Tests/NailCoreTests/ProjectTests.swift`

**Interfaces:**
- Consumes: `NailDatabase`, `importLegacy(from:)`, `WorkflowChanges`
- Produces: `AppModel(store: NailDatabase?, storeProblem: String? = nil, ...)`, `AppModel.demo(..., store: NailDatabase?, storeProblem: String? = nil, ...)`, `AppModel.openStore(at: URL) -> (store: NailDatabase?, problem: String?)`

Perilaku:
- `openStore` membuka database, lalu mengimpor. Kalau impor gagal, database tetap dipakai dan `problem` berisi "Pekerjaan lama belum bisa dipindahkan: <alasan>. File lamanya tidak diubah."
- Kalau database tidak bisa dibuka, `store` nil dan `problem` berisi "Data Nail tidak bisa dibuka: <alasan>. Perubahan tidak akan disimpan." App tetap terbuka.
- `storeProblem` tampil sebagai baris tetap di dashboard, bukan hanya toast yang hilang sendiri. Pakai komponen pemberitahuan yang sudah ada di `Kit`.
- `restore()` juga memuat alur: `changes.library(base:)`, dengan `base` = `Workflow.builtIns` setelah `designed(by:)` sesuai `settings.usesStitch`.
- Setiap perubahan `workflows` disimpan sebagai `WorkflowChanges(library:base:)` dengan `base` yang sama: simpan, hapus, Urungkan, Pulihkan alur bawaan, dan ganti Stitch. Memuat saat dibuka tidak menulis.
- `--data <folder>` mengganti `storeFolder`, untuk pemeriksaan. `--demo-log` tetap tanpa penyimpanan.
- Teks yang tidak lagi benar diganti:
  - `WorkflowEditorView.swift:147` → "Alur ini dihapus dari daftar. Pekerjaan yang sudah ada memakai salinannya sendiri."
  - Komentar kode di `AppModel.swift:310` dan `NewJobSheet.swift:8` disesuaikan.

- [ ] **Step 1: Tambah pemeriksaan yang gagal** di `ProjectCheck.swift`, bagian yang berjalan tanpa Claude, memakai pola `check(_:_:)` yang ada:
  - "alur yang diubah tetap ada": ganti nama alur pertama lewat `saveWorkflow`, buka model baru dari folder yang sama → namanya bertahan.
  - "alur yang dihapus tetap hilang" dan "Urungkan mengembalikannya".
  - "semua alur dihapus tetap kosong".
  - "ganti Stitch tidak dihitung sebagai alur yang diubah": nyalakan Stitch → `changed` kosong.
  - "database rusak tidak membuat app gagal": `openStore` pada file rusak → `store == nil`, `problem != nil`, dan isi file tetap.
- [ ] **Step 2:** `swift build`, lalu `.build/debug/NailApp --features-verify` → pemeriksaan baru gagal.
- [ ] **Step 3:** Implementasi. Setelah app memakai `NailDatabase`, hapus `JobStore.save` dan `write`. Hapus tes `jobsSurviveARestart`, yang digantikan `everythingSurvivesReopening`, dan ubah `unreadableStateIsKeptAndReported` supaya hanya memeriksa pembacaan JSON rusak. Tes impor menulis JSON contohnya sendiri dengan `JSONEncoder`.
- [ ] **Step 4:** `swift test`, lalu `scripts/make-app.sh`. Setelah build selesai, jalankan bersamaan karena tidak saling bergantung: `build/Nail.app/Contents/MacOS/NailApp --features-verify` dan `build/Nail.app/Contents/MacOS/NailApp --snapshot shots`. Keduanya harus selesai tanpa kegagalan. Lihat foto dashboard dengan `storeProblem` di mode terang dan gelap.
- [ ] **Step 5:** Commit: `Keep edited workflows and jobs in SQLite`

### Task 5: Uji dengan salinan data pemilik

- [ ] **Step 1:** Minta pemilik menutup Nail. Salin `~/Library/Application Support/com.julianreza.nail` ke folder sementara. Jangan mengubah aslinya.
- [ ] **Step 2:** Buka app dengan `--data <salinan>`. Hasil yang diharapkan: "test" dan "buat aplikasi pos" ada, dengan percakapan, dokumen, dan desain yang sama. Jangan menekan tombol yang menjalankan agent atau menulis dokumen, karena kedua pekerjaan tetap merujuk ke folder project asli.
- [ ] **Step 3:** Ubah nama satu alur, tutup, buka lagi → namanya bertahan. Periksa `sqlite3 <salinan>/nail.sqlite 'PRAGMA integrity_check; SELECT count(*) FROM job;'` → `ok` dan `2`.
- [ ] **Step 4:** Laporkan hasilnya dan minta izin pemilik sebelum membuka app baru dengan data asli. Sebelum app baru pertama kali dibuka dengan data asli, Nail lama harus sudah ditutup; kalau keduanya berjalan bersamaan, pekerjaan yang sama ditulis di dua tempat. Setelah Nail lama tertutup, baru buat satu salinan folder data di luar folder app.

**Kembali ke versi lama:**

1. Tutup Nail dulu.
2. Salin `cadangan-json/projects.json` ke folder di atasnya, dan `cadangan-json/jobs/<id>.json` ke `jobs/`. Salin satu versi saja per id: file tanpa akhiran angka. Kalau yang diinginkan versi yang lebih baru, misalnya `<id> 2.json`, salin file itu sebagai gantinya dengan nama `<id>.json`. Jangan menyalin seluruh isi `cadangan-json/`, karena `<id>.json` dan `<id> 2.json` akan tampil sebagai pekerjaan ganda. Hal yang sama berlaku untuk `projects 2.json`.
3. Biarkan `nail.sqlite` di tempatnya. Versi lama tidak membacanya, dan isinya dipakai lagi saat kembali ke versi baru.

Perubahan yang dibuat setelah pindah tidak ikut kembali.
