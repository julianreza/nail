# Supabase dan Login di Mac Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Setelah pemilik login di Setting, pekerjaan nyata di Mac disalin ke Supabase dan tetap sama setelah internet putus lalu tersambung lagi.

**Architecture:** Target baru `NailCloud` mengubah isi SQLite menjadi baris Supabase, membandingkannya dengan baris yang terakhir diterima server, lalu mengirim selisihnya lewat HTTP. Mac hanya menulis ke Supabase dan tidak pernah membaca balik salinannya. `NailApp` hanya memanggil `CloudSync` dan menampilkan statusnya di Setting.

**Tech Stack:** Swift 6.2, GRDB 7.12.1 (sudah ada), URLSession, CryptoKit, Swift Testing. Supabase: Postgres 17, Data API, Auth. CLI Supabase 3.8.0 lewat `npx`, hanya untuk tes lokal.

**Spec:** `docs/superpowers/specs/2026-12-26-supabase-hp-android-design.md`, bagian 5, 7, 9, 10, 11, 13 (tahap 2), dan 14.

**Tidak termasuk:** app Android, memasangkan HP, keputusan dari HP, dan kabar.

## Penyesuaian dari rancangan

| Rancangan | Di rencana ini | Alasan |
|---|---|---|
| Tabel antrean unggah | Tabel `uploaded` berisi sidik jari baris yang sudah diterima server. Antreannya adalah selisihnya dengan isi SQLite | Tidak ada langkah "catat ke antrean" yang bisa terlupa; unggah ulang cukup mengosongkan tabel ini |
| Pustaka Swift Supabase | HTTP langsung, seperti `StitchClient` | Hanya perlu login, perpanjang sesi, keluar, tulis, dan tandai hapus. Versi 3 yang mengubah banyak API masih alpha |
| Tabel `devices` dan `decisions` | Dibuat di tahap 4 | Baru dipakai saat HP tersambung |
| Tindakan yang boleh dilakukan di `attention` | Ditambahkan di tahap 4 | Aturannya harus sama dengan pemeriksa keputusan yang dibuat di tahap itu |
| Nomor versi dokumen | Sidik jari SHA-256 isinya | Tidak perlu penghitung, dan isi yang sama selalu memiliki versi yang sama |

**Perubahan 27 Desember 2026:** pemilik memilih langsung memakai project "nail", tanpa Supabase lokal dan Docker. `config.toml`, `scripts/tes-supabase.sh`, tes pgTAP, dan `LocalSupabaseTests` tidak dibuat. Gantinya `supabase/tests/akses.sql`, yang selalu dibatalkan di akhir, dan pemeriksaan dengan app uji di Task 6.

## Global Constraints

- `NailCore` tanpa dependency pihak ketiga, dan tesnya tetap bisa berjalan di Linux. `NailCloud` dan `NailCloudTests` berada di blok `#if os(macOS)`. Tidak ada dependency baru.
- Tidak diunggah: kode project, path folder, kunci Stitch, id sesi Claude, `files`, log aktivitas, `RULES.md`, HTML desain, dan komentar desain. Pekerjaan contoh (`folder == nil`) tidak diunggah.
- `body` di tabel `job` tidak pernah dikirim. Kolom cloud disusun satu per satu.
- Sandi tidak disimpan, tidak dicatat di log, dan dihapus dari kolom isian setelah dikirim. Di Keychain hanya ada refresh token.
- RLS aktif di setiap tabel. `anon` tidak mendapat hak apa pun. `authenticated` hanya `select`, `insert`, dan `update` pada barisnya sendiri.
- Secret key (`sb_secret_…`) dan key lama (`eyJ…`) ditolak saat build. Alamat dan publishable key tidak ditulis di repo.
- Gangguan Supabase tidak pernah menahan penyimpanan SQLite, layar, atau penutupan app.
- Tes otomatis memakai transport tiruan atau Supabase lokal. `--features-verify`, `--snapshot`, dan `--demo-log` tidak membuka jaringan atau Keychain. `--data` memakai item Keychain terpisah.
- Sampai Task 6, app hanya dibuka dengan `--data <folder salinan>`. Project Supabase pemilik tidak disentuh sampai Task 6.
- Teks app dalam bahasa Indonesia, aksen hijau laut `#2FB3A8`, tanpa oren. Pakai komponen Kit yang ada.
- Satu `@Suite struct` per file tes, bernama sama dengan filenya. Tidak ada dua `swift build` atau `swift test` bersamaan di folder yang sama.
- Commit per task di branch terpisah, tanpa push.

## Review Focus

1. Pekerjaan yang barisnya rusak di SQLite tidak terbaca, tetapi bukan dihapus: salinannya di Supabase tidak boleh ikut ditandai terhapus. → Task 2 dan 4
2. Pemilik login dengan akun lain atau build memakai project lain: semua diunggah ke tempat baru, bukan hanya perubahan terakhir. → Task 4
3. Satu baris ditolak server, misalnya karena teksnya memuat karakter NUL: pemilik melihat alasannya, dan Nail tidak mencoba terus-menerus tanpa jeda. → Task 2 dan 4
4. Nail ditutup saat agent bekerja, lalu dibuka lagi: Supabase tidak terus menampilkan "sedang berjalan". → Task 5
5. Internet putus saat sesi diperpanjang: pemilik tidak dikeluarkan. Hanya penolakan dari server yang meminta login lagi. → Task 3

## File Structure

| File | Tanggung jawab |
|---|---|
| `supabase/config.toml`, `supabase/migrations/<waktu>_salinan_pekerjaan.sql` (baru) | Tabel, hak akses, dan RLS |
| `supabase/tests/database/akses.test.sql` (baru) | Tes pgTAP untuk hak akses |
| `scripts/tes-supabase.sh` (baru) | Menyalakan Supabase lokal, menjalankan tesnya, lalu mematikannya |
| `Sources/NailCore/Presentation.swift` | `attention(in:)` juga bisa membaca `SavedJob` |
| `Sources/NailCore/JobStore.swift` | Bagian `SavedJob` yang dibutuhkan dibuka dengan `package` |
| `Sources/NailStore/Schema.swift`, `CloudRecords.swift` (baru) | Migrasi `v2`, id project, dan catatan `uploaded` |
| `Sources/NailCloud/CloudRow.swift`, `CloudRows.swift` (baru) | Bentuk baris dan isi yang boleh diunggah |
| `Sources/NailCloud/CloudClient.swift` (baru) | Login, sesi, dan permintaan HTTP |
| `Sources/NailCloud/CloudSync.swift` (baru) | Selisih, urutan kirim, dan percobaan ulang |
| `Sources/NailApp/KeychainItem.swift` (baru, dari `StitchKey.swift`) | Baca, simpan, dan hapus lewat `/usr/bin/security` |
| `Sources/NailApp/AppCloud.swift` (baru) | Menyambungkan `CloudSync` ke `AppModel` |
| `Sources/NailApp/Views/CloudCard.swift` (baru) | Kartu Supabase di Setting |
| `scripts/make-app.sh`, `.gitignore` | Alamat dan publishable key dari `supabase.env` |

---

### Task 1: Tabel dan hak akses

**Files:**
- Create: `supabase/config.toml`, `supabase/migrations/<waktu>_salinan_pekerjaan.sql`, `supabase/tests/database/akses.test.sql`, `scripts/tes-supabase.sh`
- Modify: `.gitignore` (`supabase/.temp/`, `supabase/.branches/`, `supabase.env`)

**Interfaces:**
- Produces: tabel di skema `public`. Semua memiliki `user_id uuid not null default auth.uid() references auth.users on delete cascade` dan `deleted_at timestamptz`.

| Tabel | Kunci utama | Kolom lain |
|---|---|---|
| `projects` | `user_id, id uuid` | `name text`, `position int` |
| `workflows` | `user_id, id text` | `name text`, `purpose text`, `position int`, `stages jsonb` |
| `jobs` | `user_id, id uuid` | `project_id uuid null`, `title text`, `request text`, `workflow_name text`, `phase text`, `stages jsonb`, `tickets jsonb`, `tickets_version text`, `created_at timestamptz` |
| `messages` | `user_id, job_id uuid, id uuid` | `stage_id text`, `position int`, `from_owner bool`, `text text` |
| `questions` | `user_id, job_id uuid, stage_id text` | `items jsonb` |
| `documents` | `user_id, job_id uuid, stage_id text, kind text` | `kind` hanya `final` atau `draft`, `text text`, `version text` |
| `comments` | `user_id, job_id uuid, id uuid` | `kind` hanya `document` atau `ticket`, `stage_id text null`, `ticket_id text null`, `section text`, `position int`, `text text`, `resolved bool` |
| `runs` | `user_id, job_id uuid, id uuid` | `stage_id text`, `stage_name text`, `ticket_id text null`, `agent text`, `started_at timestamptz`, `ended_at timestamptz null`, `outcome text null` |
| `attention` | `user_id, id text` | `job_id uuid`, `stage_id text null`, `ticket_id text null`, `title text`, `detail text` |

Kolom tanpa `null` adalah `not null`. Semua tabel yang memiliki `job_id` merujuk ke `jobs (user_id, id)` dengan `on delete cascade`. `jobs.project_id` merujuk ke `projects (user_id, id)`.

- [ ] **Step 1:** Pastikan `docker info` berhasil. Kalau Docker mati, berhenti dan minta pemilik membuka Docker Desktop. Unduhan pertama image Supabase disebutkan ke pemilik sebelum dijalankan.
- [ ] **Step 2:** `npx --yes supabase@3.8.0 init`, lalu di `config.toml`: `project_id = "nail"`, `[auth] enable_signup = false`. Buat migrasi dengan `npx supabase@3.8.0 migration new salinan_pekerjaan`.
- [ ] **Step 3: Tulis tes pgTAP yang gagal.** Dua pengguna A dan B dibuat langsung di `auth.users` di dalam transaksi tes. Untuk setiap tabel di atas:
  - `relrowsecurity` bernilai true;
  - `has_table_privilege('anon', tabel, hak)` false untuk `select, insert, update, delete, truncate, references, trigger`;
  - `has_table_privilege('authenticated', …)` true hanya untuk `select, insert, update`.

  Lalu dengan `set local role authenticated` dan `request.jwt.claims` milik B, untuk `jobs` dan `messages`: `select` milik A mengembalikan 0 baris; `update` milik A mengubah 0 baris; `insert` dengan `user_id` A gagal dengan `42501`; `update` baris sendiri menjadi `user_id` A gagal dengan `42501`. `insert` tanpa `user_id` tersimpan sebagai milik B.
- [ ] **Step 4:** `scripts/tes-supabase.sh`: `start` tanpa Studio, Realtime, Storage, Edge Functions, dan analytics (nama untuk `-x` diambil dari `start --help`), `db reset`, `test db`, lalu `stop` lewat `trap` hanya kalau skrip ini yang menyalakannya. Jalankan. Expected: FAIL, tabel tidak ada.
- [ ] **Step 5: Tulis migrasinya.** Per tabel: `enable row level security`; `revoke all … from public, anon, authenticated`; `grant select, insert, update … to authenticated`; tiga policy `to authenticated` dengan `(select auth.uid()) = user_id`, untuk `update` di `using` dan `with check`. Tanpa policy `delete`, tanpa view, dan tanpa `security definer`.
- [ ] **Step 6:** Jalankan skrip lagi, lalu `npx supabase@3.8.0 db advisors --local` selama database menyala. Expected: semua tes PASS; tidak ada temuan keamanan.
- [ ] **Step 7:** Commit `Add the Supabase tables and access rules`.

### Task 2: Isi yang diunggah

**Files:**
- Modify: `Package.swift`, `Sources/NailCore/Presentation.swift`, `Sources/NailCore/JobStore.swift`, `Sources/NailStore/Schema.swift`
- Create: `Sources/NailStore/CloudRecords.swift`, `Sources/NailCloud/CloudRow.swift`, `Sources/NailCloud/CloudRows.swift`
- Test: `Tests/NailStoreTests/CloudRecordsTests.swift`, `Tests/NailCloudTests/CloudRowsTests.swift`

**Interfaces:**
- Consumes: `NailDatabase.state(in:)`, `SavedJob`, `Workflow.folderIssue`.
- Produces di `NailCore`: `public func attention(for saved: SavedJob) -> [Attention]`; `attention(in:)` memakai aturan yang sama lewat satu fungsi privat `(Job, [String: [ChatMessage]])`.
- Produces di `NailStore`:

```swift
public struct CloudSource: Sendable {
    public var state: NailDatabase.State
    public var projectIDs: [String: UUID]   // path -> id
    public var damagedJobs: Set<UUID>       // barisnya ada, isinya tidak terbaca
}
public struct UploadedRow: Sendable, Equatable { public var table, key, jobID, hash: String }
extension NailDatabase {
    public func cloudSource() throws -> CloudSource
    public func uploaded(account: String) throws -> [UploadedRow]?   // nil: belum pernah, atau akun lain
    public func startUpload(account: String) throws                  // mengosongkan, lalu mencatat akunnya
    public func recordUploaded(_ rows: [UploadedRow], removed: [UploadedRow]) throws
    public func forgetUploads() throws
}
```

- Produces di `NailCloud`:

```swift
public enum CloudTable: String, CaseIterable, Sendable {
    // Urutan ini juga urutan kirimnya, karena tabel sesudahnya merujuk ke yang sebelumnya.
    case projects, workflows, jobs, messages, questions, documents, comments, runs, attention
    var keyColumns: [String]   // tanpa user_id, sama dengan Task 1
}
public enum CloudValue: Encodable, Equatable, Sendable { case text(String), int(Int), bool(Bool), json(Data), null }
public struct CloudRow: Equatable, Sendable {
    public let table: CloudTable, jobID: UUID?, values: [String: CloudValue]
    public var key: String    // JSON array nilai keyColumns
    public var hash: String   // SHA-256 hex dari JSON berkunci urut
}
public func cloudRows(_ source: CloudSource, workflows: [Workflow]) -> [CloudRow]
```

- [ ] **Step 1: Tulis tes yang gagal.** `CloudRecordsTests`:
  - database `v1` berisi data naik ke `v2` tanpa mengubah project dan pekerjaannya; setiap project mendapat id, dan id itu sama setelah `save(folders)` dan dibuka lagi;
  - project baru yang disimpan setelah migrasi juga mendapat id dari `cloudSource()`;
  - `body` satu pekerjaan dirusak: id-nya ada di `damagedJobs` dan tidak ada di `state.jobs`;
  - `uploaded(account:)` nil sebelum `startUpload`, nil untuk akun lain, dan `[]` setelah `startUpload` akun yang sama.
- [ ] **Step 2: Tulis tes yang gagal.** `CloudRowsTests`, dengan satu `SavedJob` yang mengisi semua bagiannya (percakapan, pertanyaan, draf, dokumen, desain, ketiga jenis komentar, sesi, `files`, riwayat, ticket):
  - gabungan JSON semua baris tidak memuat path folder, id sesi, HTML desain, isi `files`, atau isi komentar desain, yang masing-masing diberi penanda unik;
  - setiap baris hanya memakai nama kolom dari tabel di Task 1;
  - pekerjaan dengan `folder == nil` tidak menghasilkan baris;
  - pekerjaan yang foldernya tidak ada di daftar project tetap dikirim dengan `project_id` null;
  - `jobID` terisi untuk baris `jobs` dan semua turunannya;
  - `savedAt` berubah saja: semua `hash` tetap sama;
  - teks `"a\u{0}b"` dikirim sebagai `"ab"`, juga di dalam JSON;
  - `documents.version` sama dengan SHA-256 hex teksnya; `tickets_version` berubah kalau isi ticket berubah, dan tidak berubah kalau hanya statusnya yang berubah;
  - hanya alur dengan `folderIssue == nil` yang muncul;
  - baris `attention` sama dengan `attention(in:)` untuk `JobRunner` yang keadaannya sama.
- [ ] **Step 3:** Jalankan `swift test --filter 'CloudRecordsTests|CloudRowsTests'`. Expected: FAIL.
- [ ] **Step 4: Implementasi.** Migrasi `v2`: kolom `project.cloudID text`, tabel `uploaded (tableName, key, jobID, hash)` berkunci `tableName, key`, dan tabel `cloudAccount` satu baris. `cloudSource()` mengisi `cloudID` yang kosong di transaksi yang sama. `jobs.stages` adalah array `{id, name, kind, agent, status, message}`; `tickets` adalah array `{id, title, body, done_when, covers, depends_on, is_screen, status, message}`. Tanggal ditulis ISO 8601 UTC dengan milidetik. Anggota `SavedJob` yang dibaca `NailCloud` memakai akses `package`.
- [ ] **Step 5:** Jalankan tes di atas, lalu `swift test`. Expected: semua PASS.
- [ ] **Step 6:** Commit `Describe which job data may leave the Mac`.

### Task 3: Login dan sesi

**Files:**
- Create: `Sources/NailCloud/CloudClient.swift`, `Sources/NailApp/KeychainItem.swift`
- Modify: `Sources/NailApp/StitchKey.swift` (memakai `KeychainItem`, perilaku tetap)
- Test: `Tests/NailCloudTests/CloudClientTests.swift`

**Interfaces:**
- Produces:

```swift
public struct CloudConfig: Sendable, Equatable {
    public let url: URL, key: String
    public init?(url: String, key: String)   // https, atau http untuk 127.0.0.1; key harus sb_publishable_
}
public protocol SessionStore: Sendable {
    func read() async -> String?
    func save(_ refreshToken: String) async -> Bool
    func delete() async
}
public enum CloudError: Error, Equatable {
    case signedOut, wrongLogin, offline, busy, rejected(String)
}
public actor CloudClient {
    public typealias Transport = @Sendable (URLRequest) async throws -> (Data, Int)
    public init(config: CloudConfig, sessions: any SessionStore, transport: @escaping Transport = Self.network)
    public func signIn(email: String, password: String) async throws(CloudError) -> CloudUser
    public func resume() async throws(CloudError) -> CloudUser?   // nil kalau tidak ada sesi tersimpan
    public func signOut() async
    public func upsert(_ rows: [CloudRow]) async throws(CloudError)
    public func markDeleted(_ rows: [UploadedRow], in table: CloudTable) async throws(CloudError)
    public func markAllDeleted(in table: CloudTable, except jobs: Set<UUID>) async throws(CloudError)
}
public struct CloudUser: Sendable, Equatable { public let id: UUID, email: String }
```

Permintaan: `POST /auth/v1/token?grant_type=password` dan `?grant_type=refresh_token`; `POST /auth/v1/logout?scope=local`; `POST /rest/v1/<tabel>?on_conflict=user_id,<kunci>` dengan `Prefer: resolution=merge-duplicates,return=minimal`; `PATCH /rest/v1/<tabel>` berisi `deleted_at`, selalu dengan filter: kunci barisnya, atau `deleted_at=is.null` untuk `markAllDeleted`. Header `apikey` berisi publishable key dan `Authorization: Bearer` berisi token akses. Setiap baris `upsert` memuat `deleted_at: null`.

| Jawaban | Menjadi |
|---|---|
| Login 400 dengan `invalid_credentials` | `wrongLogin` |
| Login ditolak karena hal lain, misalnya email belum dikonfirmasi | `rejected` berisi `msg` dari server |
| Perpanjang sesi 400, 401, atau 403 | `signedOut`, token di Keychain dihapus |
| `URLError` apa pun | `offline`, token tetap |
| 408, 429, dan semua 5xx | `busy`, token tetap |
| Data API 401 | perpanjang sesi dan ulangi satu kali, lalu `signedOut` |
| Data API 4xx lainnya | `rejected` berisi `message` dari server |

- [ ] **Step 1: Tulis tes yang gagal** dengan transport tiruan dan `SessionStore` di memori: setiap baris tabel di atas; dua permintaan bersamaan dengan token habis hanya memperpanjang sesi satu kali; refresh token baru sudah tersimpan sebelum permintaan data dikirim; `save` yang gagal tidak menggagalkan login; `CloudConfig` menolak `sb_secret_`, `eyJ`, dan `http://` selain `127.0.0.1`; sandi tidak muncul di `CloudError` atau `URL`.
- [ ] **Step 2:** Jalankan `swift test --filter CloudClientTests`. Expected: FAIL.
- [ ] **Step 3: Implementasi.** Token akses dianggap habis 60 detik sebelum `expires_in`, dihitung dari jam Mac saat jawaban diterima. Pengalihan HTTP ditolak supaya token tidak terkirim ke alamat lain. Batas waktu permintaan 30 detik.
- [ ] **Step 4: `KeychainItem(service:)`** memuat `read()`, `save(_:)`, dan `delete()` dari `StitchKey`, dengan nilai lewat stdin dan hanya karakter yang sekarang diizinkan. Batas panjang menjadi parameter: Stitch tetap 20 sampai 200, refresh token 8 sampai 1000. Item: `nail-supabase`; dengan `--data`: `nail-supabase-uji-` ditambah sidik jari folder datanya.
- [ ] **Step 5:** Jalankan tes, lalu `swift test`. Expected: semua PASS.
- [ ] **Step 6:** Commit `Sign in to Supabase without a client library`.

### Task 4: Menyalin perubahan

**Files:**
- Create: `Sources/NailCloud/CloudSync.swift`
- Test: `Tests/NailCloudTests/CloudSyncTests.swift`, `Tests/NailCloudTests/LocalSupabaseTests.swift`
- Modify: `scripts/tes-supabase.sh`

**Interfaces:**
- Consumes: `cloudRows`, `CloudClient`, `NailDatabase` bagian cloud.
- Produces:

```swift
public enum CloudStatus: Equatable, Sendable {
    case signedOut(expired: Bool)
    case uploading
    case upToDate(Date)
    case waiting(CloudError)      // offline atau busy; dicoba lagi sendiri
    case failed(String)           // ditolak server; dicoba lagi saat data berubah atau diminta
}
public actor CloudSync {
    public init(database: NailDatabase, client: CloudClient, project: URL, workflows: [Workflow],
                pause: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) },
                report: @escaping @Sendable (CloudStatus, CloudUser?) -> Void)
    public func start() async
    public func signIn(email: String, password: String) async throws(CloudError)
    public func signOut() async
    public func changed(workflows: [Workflow]? = nil)
    public func uploadEverything() async
}
```

Satu putaran:
1. Baca `cloudSource()` dan susun semua baris.
2. `uploaded(account:)` nil: untuk setiap tabel `markAllDeleted`, kecuali baris milik `damagedJobs`, lalu `startUpload`. `account` adalah alamat project ditambah id pengguna.
3. Kirim baris yang `hash`-nya berbeda, menurut urutan `CloudTable`, paling banyak 200 baris atau 1 MB per permintaan. Catat setiap kiriman yang diterima sebelum mengirim berikutnya, dengan `hash` yang dikirim.
4. Baris di `uploaded` yang tidak lagi ada ditandai terhapus, kecuali `jobID`-nya ada di `damagedJobs`. Alur dilewati kalau `state.workflows` nil dan ada data yang tidak terbaca.
5. Kalau ada perubahan selama putaran, ulangi dari 1.

`changed` menunggu 2 detik supaya perubahan beruntun digabung. Percobaan ulang untuk `offline` dan `busy`: 5, 15, 60, lalu setiap 300 detik; `changed` memulai lebih cepat, tetapi tidak lebih cepat dari 5 detik sejak kegagalan terakhir.

- [ ] **Step 1: Tulis tes yang gagal** dengan server tiruan yang menyimpan baris di memori dan `pause` yang dikendalikan tes:
  - putaran pertama membuat isi server sama dengan `cloudRows`; putaran kedua tanpa perubahan tidak mengirim apa pun;
  - satu pesan baru hanya mengirim baris yang berubah;
  - server gagal pada permintaan ke-n, untuk setiap n, lalu pulih: isi akhirnya sama dan tidak ada baris yang hilang;
  - jawaban hilang setelah server menyimpan: putaran berikutnya tidak menggandakan;
  - pekerjaan berubah saat sedang dikirim: isi akhir server adalah yang terbaru;
  - pesan yang hilang dari SQLite ditandai terhapus; pekerjaan rusak tidak ditandai, juga setelah `uploadEverything`;
  - ganti akun: semua baris dikirim ke akun baru;
  - `uploadEverything` memulihkan server yang dikosongkan dan menandai baris yang hanya ada di server;
  - `rejected`: status `failed` dengan pesannya, dan tidak ada permintaan baru sampai `changed` atau `uploadEverything`;
  - `signedOut`: tidak ada permintaan data sampai login lagi.
- [ ] **Step 2:** Jalankan `swift test --filter CloudSyncTests`. Expected: FAIL.
- [ ] **Step 3: Implementasi `CloudSync`.**
- [ ] **Step 4:** Jalankan lagi. Expected: PASS.
- [ ] **Step 5: `LocalSupabaseTests`** aktif hanya kalau `NAIL_LOCAL_SUPABASE_URL` dan `NAIL_LOCAL_SUPABASE_KEY` ada dan alamatnya `127.0.0.1`. Skrip membuat dua pengguna uji lewat Auth admin lokal dengan sandi acak yang tidak dicetak. Tes: login, unggah, baca lagi lewat REST dan cocokkan; pengguna kedua dan permintaan tanpa login tidak melihat baris apa pun; daftar akun baru ditolak; sesi bisa diperpanjang; setelah `signOut`, perpanjangan ditolak.
- [ ] **Step 6:** Jalankan `scripts/tes-supabase.sh`, lalu `swift test`. Expected: semua PASS; tes lokal dilewati saat `swift test` biasa.
- [ ] **Step 7:** Commit `Copy job changes to Supabase and catch up after failures`.

### Task 5: Setting dan app

**Files:**
- Create: `Sources/NailApp/AppCloud.swift`, `Sources/NailApp/Views/CloudCard.swift`
- Modify: `scripts/make-app.sh`, `AppModel.swift`, `AppProjects.swift`, `NailApp.swift`, `SettingsScreen.swift`, `Snapshots.swift`, `ProjectCheck.swift`, `Sources/NailCore/JobStore.swift`

**Interfaces:**
- Consumes: `CloudSync`, `CloudStatus`, `KeychainItem`.
- Produces: `AppModel.cloud: CloudSync?` (nil tanpa `store`, tanpa konfigurasi, atau di mode pemeriksaan), `AppModel.cloudStatus: CloudStatus?`, `AppModel.cloudUser: CloudUser?`, `SavedJob.wasRunning: Bool`.

- [ ] **Step 1: Tulis pemeriksaan yang gagal** di `ProjectCheck.offline`, dengan transport tiruan:
  - simpan pekerjaan, project, dan alur masing-masing memicu unggahan;
  - transport yang tidak pernah menjawab: penyimpanan SQLite tetap berhasil dan `quit()` tetap selesai;
  - pekerjaan yang disimpan saat agent bekerja, lalu dibuka lagi: SQLite dan server berisi tahap yang terhenti, bukan `running`; pekerjaan lain tidak ditulis ulang;
  - sesi ditolak server: satu toast "Login Supabase habis. Masuk lagi di Setting.", tidak berulang;
  - tanpa konfigurasi tidak ada jaringan dan tidak ada akses Keychain.
- [ ] **Step 2:** Jalankan `scripts/make-app.sh` dan `--features-verify`. Expected: pemeriksaan baru GAGAL.
- [ ] **Step 3: Konfigurasi build.** `make-app.sh` membaca `supabase.env` (`NAIL_SUPABASE_URL`, `NAIL_SUPABASE_KEY`) kalau ada, menolak nilai yang tidak sah dengan pesan jelas, lalu menulisnya ke `Info.plist` sebagai `NailSupabaseURL` dan `NailSupabaseKey`. Tanpa file itu, build tetap berhasil.
- [ ] **Step 4: Sambungkan.** `changed()` dipanggil setelah penyimpanan SQLite berhasil di `write(_:)` dan `keepWorkflows()`. Di `restore()`, hanya pekerjaan dengan `wasRunning` yang disimpan sekali. `quit()` tidak menunggu unggahan; sisanya dikirim saat Nail dibuka lagi.
- [ ] **Step 5: Kartu Supabase** di Setting, di bawah kartu Google Stitch:

| Keadaan | Isi |
|---|---|
| Tanpa konfigurasi | "Build ini belum dihubungkan ke Supabase." |
| Belum login | "Percakapan, dokumen, ticket, dan komentar pekerjaan nyata akan disalin ke project Supabase Anda. Kode project tidak ikut." Kolom Email dan Sandi, tombol "Masuk" |
| Sandi salah | "Email atau sandi salah." |
| Sesi habis | "Login habis. Masuk lagi untuk melanjutkan. Data di Mac tetap aman." |
| Mengirim | "Mengirim perubahan…" |
| Selesai | "Semua perubahan terkirim. Terakhir pukul 12.03." |
| `offline` | "Menunggu internet. Perubahan dikirim setelah tersambung." |
| `busy` | "Supabase belum bisa dihubungi. Dicoba lagi otomatis." |
| `failed` | "Supabase menolak data: <pesan>" dengan warna bahaya, tombol "Coba lagi" |
| Sudah login | Email, tombol "Unggah ulang semua" dan "Keluar" dengan keterangan "Salinan di Supabase tidak dihapus." |

- [ ] **Step 6: Foto layar** `setting-supabase-keluar`, `setting-supabase-masuk`, dan `setting-supabase-ditolak`, terang dan gelap, lebar dan sempit. Lihat hasilnya: semua teks terbaca, tidak ada yang bertumpuk, dan kartu lain tidak berubah.
- [ ] **Step 7:** Jalankan `swift test`, `scripts/make-app.sh`, lalu `--features-verify` dan `--snapshot` bersamaan. Expected: semua PASS, 0 GAGAL.
- [ ] **Step 8:** Commit `Let the owner sign in and see the Supabase copy status`.

### Task 6: Project Supabase pemilik

Dikerjakan pengendali bersama pemilik, bukan subagent. Setiap langkah yang mengubah project Supabase atau membuka data asli meminta izin dulu.

- [ ] **Step 1:** Pastikan dengan pemilik bahwa project tujuan adalah "nail" di Singapura (dibuat 25 Desember 2026, tanpa tabel), bukan "bot-nail".
- [ ] **Step 2:** Setelah diizinkan, terapkan migrasi Task 1 ke project itu. Periksa daftar tabel dan temuan keamanan. Expected: 9 tabel, tidak ada temuan keamanan.
- [ ] **Step 3:** Pemilik melakukan sendiri di dashboard Supabase: mematikan pendaftaran akun baru, lalu membuat satu pengguna dengan email dan sandi yang kuat. Periksa bahwa pendaftaran lewat API ditolak.
- [ ] **Step 4:** Isi `supabase.env` dengan alamat project dan publishable key. Bangun app, salin data asli ke folder sementara, dan buka app dengan `--data <salinan>`. Pemilik mengetik sandinya sendiri.
- [ ] **Step 5:** Cocokkan jumlah dan isi baris di Supabase dengan salinan SQLite. Minta pemilik mematikan Wi-Fi sebentar, ubah satu alur di app uji, nyalakan lagi, dan pastikan perubahannya sampai.
- [ ] **Step 6:** Laporkan hasilnya. Setelah pemilik mengizinkan: tutup Nail, buat cadangan baru, pasang versi baru, dan pemilik login. Cocokkan sekali lagi.

**Kembali ke versi lama:** Nail tahap 1 menolak database `v2` dengan "Data ini dibuat Nail yang lebih baru." Untuk kembali, tutup Nail dan pakai cadangan dari Step 6. Salinan di Supabase boleh dibiarkan.

## Batas yang diketahui

- Isi yang dihapus di Mac hanya ditandai terhapus di Supabase; teksnya masih ada di server sampai dibersihkan.
- Perubahan pada dua detik terakhir sebelum Nail ditutup baru terkirim saat Nail dibuka lagi.
- Setiap putaran membaca semua pekerjaan dari SQLite. Ini cukup untuk puluhan pekerjaan; kalau terasa berat, batasi ke pekerjaan yang berubah.
- Path folder yang ditulis agent atau pemilik di dalam teks percakapan dan dokumen tetap ikut terunggah.
