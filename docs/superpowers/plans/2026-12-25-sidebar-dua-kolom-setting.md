# Sidebar Dua Kolom dan Layar Setting: Rencana Implementasi

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Kolom kiri Nail menjadi strip menu timbul ditambah kolom pekerjaan, dan ada layar Setting yang isinya benar-benar berlaku dan tersimpan.

**Architecture:** Nilai setelan dan penyimpanannya ada di `NailCore` (`AppSettings`), supaya bisa dites tanpa UI. `AppModel` memegang setelan dan satu `AgentSlots` yang dipakai semua pekerjaan. `SidebarView` tetap menjadi wadah kedua kolom dan pemilik satu penanda cair; kapsul strip digambar di belakang penanda itu.

**Tech Stack:** Swift 6.2, SwiftUI, macOS 26, swift-testing. Tanpa dependensi baru.

**Spec:** `docs/superpowers/specs/2026-12-25-sidebar-dua-kolom-setting-design.md`

## Global Constraints

- Agent bersamaan: 1 sampai 8, awalnya 3. Cegah Mac tidur: awalnya menyala.
- Lebar strip dan kolom pekerjaan bersama sekitar 312 poin. Semua isi strip muat di 1000 x 640.
- Logo di puncak kapsul: huruf N timbul dengan tetes coral dari `NailMark`, tanpa kotak dan tanpa tulisan, bukan tombol.
- Urutan strip di bawah logo: Dashboard, Butuh Anda, Alur, Jadwal, Linimasa, Dokumen; Setting di dasar kapsul.
- Memakai komponen, warna, dan gerakan Nail yang ada: tanpa kaca, tanpa animasi memudar pengganti lelehan. Reduce Motion memindahkan semuanya langsung.
- Foto layar dan pemeriksaan otomatis tidak membaca atau mengubah setelan pemilik.
- Teks UI dan komentar berbahasa Indonesia. `NailCore` tidak mengimpor AppKit atau SwiftUI.
- Kerjakan di branch baru `claude/sidebar-dua-kolom`. Jangan push. Commit pertama berisi rancangan dan rencana ini: `git commit -m "Plan the two-column sidebar and settings"`. Setiap commit hanya memuat file tugasnya.

**Perintah bersama.** Build membutuhkan Xcode, bukan CommandLineTools. Satu build saja pada satu waktu; pemeriksaan sesudahnya dijalankan bersamaan.

```bash
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
swift build --product NailApp && B="$(swift build --show-bin-path)/NailApp"
```

Garis dasar 25 Desember 2026: 113 tes lulus, dan `--features-verify`, `--newjob-verify`, `--demo-verify` keluar dengan 0.

## Review Focus

1. Nilai tersimpan rusak atau di luar batas: app tetap terbuka dengan nilai sah (Task 1).
2. Tombol tambah dan kurang ditekan cepat: batas yang berlaku sama dengan angka terakhir di layar (Task 2).
3. Setting dibuka saat alur belum disimpan: ditanya dulu, perubahan tidak hilang diam-diam (Task 3).
4. ⌘, ditekan saat jendela utama tertutup atau pencarian cepat terbuka: Setting tetap terlihat (Task 3 dan 5).
5. App baru dibuka dan ikon pertama mendapat fokus otomatis: nama menu tidak ikut muncul di foto layar atau menempel di jendela (Task 4 dan 5).

## Susunan file

| File | Tugas |
|---|---|
| `Sources/NailCore/AppSettings.swift` (baru) | Nilai setelan, batas sah, baca dan simpan |
| `Sources/NailCore/AgentSlots.swift` | Batas bisa dibaca; rentang sah dipakai bersama |
| `Sources/NailCore/Demo/DemoData.swift` | Pekerjaan contoh menerima slot dari luar |
| `Sources/NailApp/AppModel.swift`, `AppFeatures.swift` | Memegang setelan, menerapkannya, membuka Setting |
| `Sources/NailApp/Views/SettingsScreen.swift` (baru) | Layar Setting |
| `Sources/NailApp/Views/MenuStrip.swift` (baru) | Logo dan ikon menu di dalam kapsul |
| `Sources/NailApp/Kit/NailMark.swift` | Logo sebagai view yang bisa dipakai di layar |
| `Sources/NailApp/Views/SidebarView.swift` | Wadah dua kolom, kapsul, penanda, kolom pekerjaan |
| `Sources/NailApp/Kit/Popover.swift`, `NumberInput.swift` | Keterangan di sisi kanan; baris penjelasan |
| `RootView.swift`, `ScheduleScreen.swift`, `NailApp.swift`, `Snapshots.swift` | Rute, teks sakelar, ⌘, dan pemeriksaan, foto |

---

### Task 1: Setelan yang tersimpan

**Files:**
- Create: `Sources/NailCore/AppSettings.swift`
- Modify: `Sources/NailCore/AgentSlots.swift`
- Test: `Tests/NailCoreTests/AppSettingsTests.swift`

**Interfaces — Produces:**
- `AgentSlots.range: ClosedRange<Int>` (`public static let`, `1...8`) dan `public private(set) var limit: Int`
- `public struct AppSettings: Equatable, Sendable` dengan `var agentLimit: Int` yang selalu dijepit ke `AgentSlots.range`, `var keepsAwake: Bool`, `init(agentLimit: Int = 3, keepsAwake: Bool = true)`, `init(from defaults: UserDefaults)`, `func save(to defaults: UserDefaults)`

- [x] **Step 1: Tulis tes yang gagal**

```swift
import Foundation
import Testing
@testable import NailCore

/// Tempat simpan sementara; dihapus setelah tes.
private func withDefaults(_ body: (UserDefaults) -> Void) {
    let name = "nail-tes-\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: name)!
    defer { defaults.removePersistentDomain(forName: name) }
    body(defaults)
}

@Test func emptyDefaultsGiveTheStartingSettings() {
    withDefaults { #expect(AppSettings(from: $0) == AppSettings(agentLimit: 3, keepsAwake: true)) }
}

@Test func savedSettingsComeBack() {
    withDefaults {
        AppSettings(agentLimit: 6, keepsAwake: false).save(to: $0)
        #expect(AppSettings(from: $0) == AppSettings(agentLimit: 6, keepsAwake: false))
    }
}

@Test func brokenOrOutOfRangeValuesBecomeValid() {
    withDefaults {
        $0.set("banyak", forKey: "agentLimit")
        $0.set("mungkin", forKey: "keepsAwake")
        #expect(AppSettings(from: $0) == AppSettings())
        $0.set(99, forKey: "agentLimit")
        #expect(AppSettings(from: $0).agentLimit == 8)
        $0.set(-4, forKey: "agentLimit")
        #expect(AppSettings(from: $0).agentLimit == 1)
    }
}

@Test func changingTheLimitStaysInRange() {
    var settings = AppSettings()
    settings.agentLimit = 12
    #expect(settings.agentLimit == 8)
}
```

- [x] **Step 2: Jalankan** `scripts/test.sh --filter AppSettingsTests`. Expected: gagal kompilasi, `AppSettings` belum ada.
- [x] **Step 3: Buat `AppSettings`** dengan kunci `agentLimit` dan `keepsAwake`. Baca lewat `object(forKey:) as? Int` dan `as? Bool`, bukan `integer(forKey:)`, supaya nilai yang tidak ada bisa dibedakan dari 0. Pindahkan rentang 1 sampai 8 di `AgentSlots.clamp` ke `AgentSlots.range`.
- [x] **Step 4: Jalankan** `scripts/test.sh`. Expected: 117 tes lulus.
- [x] **Step 5: Commit** `git commit -m "Add stored app settings"`

---

### Task 2: Setelan berlaku untuk semua pekerjaan

**Files:**
- Modify: `Sources/NailCore/Demo/DemoData.swift`, `Sources/NailApp/AppModel.swift`, `Sources/NailApp/AppFeatures.swift`, `Sources/NailApp/NailApp.swift`, `Sources/NailApp/Views/ScheduleScreen.swift`
- Test: `Tests/NailCoreTests/JobRunnerTests.swift`, `DemoRun.verifyFeatures()` di `NailApp.swift`

**Interfaces**
- Consumes: `AppSettings`, `AgentSlots.limit` dari Task 1
- Produces:
  - `DemoData.runners(speed: Double, slots: AgentSlots = AgentSlots(), now: Date = Date()) -> [JobRunner]`
  - `AppModel.init(...)` dengan dua parameter tambahan di akhir: `settings: AppSettings = AppSettings(), defaults: UserDefaults? = nil`
  - `AppModel.demo(speed: Double, defaults: UserDefaults? = nil) -> AppModel`
  - `private(set) var settings: AppSettings`, `func setAgentLimit(_ limit: Int)`, `func setKeepsAwake(_ on: Bool)`

- [x] **Step 1: Tulis tes yang gagal** di `JobRunnerTests.swift`

```swift
@MainActor @Test func raisingTheLimitStartsQueuedDemoWork() async throws {
    let slots = AgentSlots(limit: 1)
    try await slots.acquire()
    let runners = DemoData.runners(speed: 0, slots: slots)
    func progressed() -> Bool {
        !runners[0].permissions.isEmpty || runners[0].job.tickets.contains { $0.status == .merged }
    }
    try await Task.sleep(for: .milliseconds(50))
    #expect(!progressed())
    await slots.setLimit(2)
    await waitFor { progressed() }
    #expect(progressed())
}

@Test func loweringTheLimitQueuesTheNextAgent() async throws {
    let slots = AgentSlots(limit: 2)
    try await slots.acquire()
    try await slots.acquire()
    await slots.setLimit(1)
    let started = Flag(false)
    let next = Task { try await slots.acquire(); started.value = true }
    await slots.release()
    try await Task.sleep(for: .milliseconds(30))
    #expect(!started.value)
    await slots.release()
    try await next.value
    #expect(started.value)
}
```

- [x] **Step 2: Jalankan** `scripts/test.sh --filter Limit`. Expected: gagal kompilasi, `runners` belum menerima `slots`.
- [x] **Step 3: Sambungkan slot.** `demo` membaca `AppSettings(from:)` kalau `defaults` ada, membuat satu `AgentSlots(limit: settings.agentLimit)`, lalu memberikannya ke `DemoData.runners` dan `AppModel`. Hanya `NailApp.init` yang mengirim `defaults: .standard`; foto dan pemeriksaan memakai `nil`, yang berarti tidak membaca dan tidak menyimpan.
- [x] **Step 4: Buat kedua fungsi pengubah.** Keduanya mengubah `settings` lalu menyimpan kalau `defaults` ada. `setAgentLimit` menerapkan batas lewat `Task { await slots.setLimit(settings.agentLimit) }`, yang membaca nilai terbaru saat berjalan, bukan nilai saat ditekan. `setKeepsAwake` memanggil `updateSleep()`.
- [x] **Step 5: Lebarkan cegah tidur.** Hapus `keepsAwake` dan `startedBySchedule` dari `AppModel`. Di `updateSleep()`, syaratnya menjadi `settings.keepsAwake && (!scheduled.isEmpty || !liveRuns.isEmpty)`; `liveRuns` sudah mengecualikan yang menunggu pemilik. Alasan aktivitasnya "Agent Nail bekerja atau terjadwal". Sakelar di `ScheduleScreen` memakai `settings.keepsAwake` dan `setKeepsAwake`, dengan penjelasan "Selama agent bekerja atau ada jadwal".
- [x] **Step 6: Tambah pemeriksaan** di akhir `verifyFeatures()`, sebelum `window.close()`

```swift
let suite = "nail-periksa-\(UUID().uuidString)"
let store = UserDefaults(suiteName: suite)!
defer { store.removePersistentDomain(forName: suite) }
let busy = AppModel.demo(speed: 30, defaults: store)
_ = await wait { !busy.liveRuns.isEmpty }
busy.updateSleep()
check("agent bekerja menahan Mac tanpa jadwal", busy.sleepBlocker != nil)
busy.setKeepsAwake(false)
check("sakelar mati melepas Mac", busy.sleepBlocker == nil)
for limit in 1...12 { busy.setAgentLimit(limit) }
try? await Task.sleep(for: .milliseconds(100))
let applied = await busy.slots.limit
check("batas yang ditekan cepat berakhir di angka terakhir", applied == 8 && busy.settings.agentLimit == 8)
check("setelan kembali setelah app dibuka lagi",
      AppModel.demo(speed: 0, defaults: store).settings == AppSettings(agentLimit: 8, keepsAwake: false))
```

- [x] **Step 7: Jalankan** `scripts/test.sh`, lalu build dan `"$B" --features-verify`. Expected: 119 tes lulus; semua baris `LULUS`, termasuk tiga baris "Mac" yang lama.
- [x] **Step 8: Commit** `git commit -m "Apply agent limit and keep-awake settings to every job"`

---

### Task 3: Layar Setting

**Files:**
- Create: `Sources/NailApp/Views/SettingsScreen.swift`
- Modify: `Sources/NailApp/AppModel.swift`, `AppFeatures.swift`, `NailApp.swift`, `Snapshots.swift`, `Views/RootView.swift`, `Kit/NumberInput.swift`

**Interfaces**
- Consumes: `settings`, `setAgentLimit`, `setKeepsAwake` dari Task 2
- Produces: `AppModel.Selection.settings` (menggantikan `.agents`, yang tidak pernah punya layar), `func openSettings()`, `struct SettingsScreen: View` dengan `let model: AppModel`

- [x] **Step 1: Tambah pemeriksaan yang gagal** di `verifyFeatures()`, setelah pemeriksaan Esc

```swift
await openPalette()
for letter in "setting" { await press(String(letter), 0) }
await press("\r", 36)
check("pencarian cepat membuka Setting", model.selection == .settings && !model.showsPalette)
model.select(.dashboard)
model.showsPalette = true
model.openSettings()
check("⌘, menutup pencarian dan membuka Setting", model.selection == .settings && !model.showsPalette)
let editing = AppModel(selection: .workflows)
editing.editorHasUnsaved = { true }
editing.openSettings()
check("alur belum disimpan ditanya dulu", editing.selection == .workflows && editing.showsDiscardPrompt)
```

- [x] **Step 2: Build.** Expected: gagal, `.settings` dan `openSettings` belum ada.
- [x] **Step 3: Rute dan pintu masuk.**
  - `openSettings()` menutup pencarian cepat lalu memanggil `select(.settings)`.
  - Pencarian cepat: "Buka Setting", keterangan "Agent bersamaan dan cegah Mac tidur", simbol `gearshape`, diletakkan sebelum "Buka Jadwal" supaya pemeriksaan panah yang lama tetap berlaku.
  - `SettingsCommand` di `CommandGroup(replacing: .appSettings)`: tombol "Setting…", ⌘, , memanggil `openWindow(id: "utama")` lalu `openSettings()`. Mati dengan syarat yang sama seperti Pencarian Cepat.
- [x] **Step 4: Buat `SettingsScreen`.** Judul, jarak, dan `ScrollView` mengikuti `ScheduleScreen`. Dua `kitCard(padding: 22, radius: Theme.sectionRadius)` berdampingan, bertumpuk lewat `ViewThatFits` kalau tidak muat (lebar minimum kartu 340).

| Tempat | Teks |
|---|---|
| Judul, keterangan | "Setting", "Berlaku untuk semua project" |
| Kartu 1 | "Cara kerja" |
| `KitNumberInput` | "Agent bersamaan", penjelasan "1 sampai 8, sisanya antre" |
| `KitSwitch` | "Cegah Mac tidur", penjelasan "Selama agent bekerja atau ada jadwal" |
| Kartu 2 | "Agent"; satu baris per `AgentID.allCases` dengan `KitAvatar(symbol:)` dan nama |
| Status | Claude "Agent contoh"; Codex dan Hermes "Menyusul" |

  `KitNumberInput` mendapat `var detail: String?`, ditulis seperti penjelasan di `KitSwitch`.
- [x] **Step 5: Tambah foto** `setting` (1440 x 900) dan `setting-sempit` (1000 x 640) dari `AppModel.demo(speed: 0)`.
- [x] **Step 6: Build, lalu jalankan bersamaan** `"$B" --features-verify` dan `"$B" --snapshot build/shots setting`. Expected: semua `LULUS`, empat PNG. Lihat keempatnya: tidak ada teks terpotong, tombol kurang dan tambah utuh.
- [x] **Step 7: Commit** `git commit -m "Add the settings screen"`

---

### Task 4: Strip timbul dan kolom pekerjaan

**Files:**
- Create: `Sources/NailApp/Views/MenuStrip.swift`
- Modify: `Sources/NailApp/Views/SidebarView.swift`, `Kit/Popover.swift`, `Kit/NailMark.swift`, `Snapshots.swift`

**Interfaces**
- Consumes: `.settings`, `openSettings()` dari Task 3
- Produces:
  - `struct MenuStrip: View` dengan `let model: AppModel`, `var showsNames = false`, `static let width: CGFloat = 56`
  - `struct NailLogo: View` dengan `var size: CGFloat = 36`
  - `KitTooltip` dengan `var edge: HorizontalEdge?` (`nil` berarti di atas, seperti sekarang)
  - `SidebarView.width` menjadi 312

- [x] **Step 1: Tambah foto** `strip-nama` (320 x 640): `SidebarView` dengan semua nama ditampilkan lewat `showsNames`. Teruskan nilainya dari `SidebarView`.
- [x] **Step 2: Keterangan di kanan.** Dengan `edge: .trailing`, `KitTooltip` diletakkan 10 poin di kanan isinya dan rata tengah tegak. Animasinya mengikuti `shown`, bukan `hovered`, supaya fokus keyboard juga bergerak. Keterangan tidak menerima klik.
- [x] **Step 3: Buat `NailLogo`** di `NailMark.swift`. Hurufnya `NailMark.letter` yang diskalakan dari kotak 100 x 100, digambar lewat `Surface` dengan kedalaman `.small(1)` dan warna `Theme.base`, supaya arah cahayanya ikut benar di foto. Tetesnya lingkaran `Theme.coral` di `NailMark.drop` berukuran `NailMark.dropSize`. Pasang `accessibilityHidden(true)`. Jangan menggambar ulang bentuknya; splash dan ikon Dock memakai sumber yang sama.
- [x] **Step 4: Buat `MenuStrip`.** `NailLogo` berada paling atas dalam ruang 44 x 44, 6 poin di atas Dashboard. Tombol ikon 44 x 44 dengan simbol yang sudah dipakai sidebar, ditambah `gearshape` untuk Setting. Setiap tombol memakai `markerSpot(_, _, radius: 22)`, `focusable(interactions: .activate)`, `kitFocusRing`, label, dan sifat `isSelected`.
  - Nama muncul saat kursor di atasnya, atau saat fokus keyboard **dan** `!Capture.isOffscreen`, karena jendela foto memberi fokus ke ikon pertama.
  - Butuh Anda: `CountBadge` di sudut kanan atas, hilang kalau 0. Namanya "Butuh Anda, 3 menunggu", atau "Butuh Anda" kalau 0.
  - Dokumen: warna `Theme.secondary`, bukan tombol, bernama "Dokumen, segera".
- [x] **Step 5: Susun ulang `SidebarView`** menjadi `HStack` berisi strip dan kolom pekerjaan (pencarian, daftar, Pekerjaan baru). Jarak kiri 14, antar kolom 14, kolom pekerjaan 210, kanan 18, atas 44, bawah 24. Hapus baris menu lama. Strip memakai `zIndex(1)` supaya nama menu tampil di atas kolom pekerjaan.

  Urutan lapisan menentukan apakah penandanya terlihat: `liquidMarker` dipasang di `HStack`, lalu kapsul dipasang **sesudahnya** sebagai `background(alignment: .leading)`, dengan `Surface` timbul dan `meltCard(28)`. Kapsul tidak boleh menjadi latar `MenuStrip`, karena akan menutupi penanda.
- [x] **Step 6: Build, lalu jalankan bersamaan** `--features-verify`, `--newjob-verify 0.05`, `--demo-verify 0.05`, dan `--snapshot build/shots <awalan>` untuk `strip-nama`, `dashboard`, `job`, `setting`, `butuh-anda-padat`, `jadwal`. Expected: semua keluar dengan 0.
- [x] **Step 7: Lihat fotonya**, terang dan gelap. Logo terbaca sebagai huruf N di kedua mode, dan tetesnya tidak menempel ke huruf. Kapsul timbul dan penanda cekung terlihat di dalamnya; logo dan tujuh ikon utuh pada 640; angka 20 tidak terpotong; nama menu hanya ada di `strip-nama`; isi layar tidak bertabrakan pada 1000.
- [x] **Step 8: Commit** `git commit -m "Split the sidebar into a raised menu strip and a job column"`

---

### Task 5: Bukti di jendela sungguhan

**Files:**
- Modify: `docs/superpowers/specs/2026-12-23-nail-agent-workflow-app-design.md` (bagian 10), rencana ini

- [x] **Step 1: Jalankan** `scripts/test.sh`, sesudahnya `scripts/make-app.sh`. Expected: 119 tes lulus dan `Jadi: build/Nail.app`.
- [x] **Step 2: Jalankan bersamaan** ketiga pemeriksaan dan foto lengkap (`--snapshot build/shots`) dari `build/Nail.app`. Expected: semua keluar dengan 0. Lihat setiap foto yang memuat sidebar.
- [ ] **Step 3: Buka `build/Nail.app` dan coba di jendela yang tampil**
  - Saat baru dibuka, tidak ada nama menu yang menempel.
  - Kursor di atas setiap ikon memunculkan namanya; Tab memunculkannya juga.
  - Tutup jendela utama, tekan ⌘, : jendela kembali dengan Setting terbuka.
  - Ubah batas menjadi 5 dan matikan cegah tidur, tutup app dengan ⌘Q, buka lagi: nilainya tetap. Kembalikan ke nilai semula.
- [ ] **Step 4: Rekam gerakannya** dari jendela yang tampil: menu ke menu, menu ke pekerjaan, dan masuk ke Setting. Periksa per bingkai bahwa penanda mengalir melewati tepi kapsul tanpa hilang atau terpotong. Kalau putus di antara kolom, perbaiki sebelum lanjut.
- [x] **Step 5: Catat di spec utama** bahwa sidebar sekarang dua kolom, dengan tautan ke rancangan ini. Centang rencana ini dan tulis penyimpangan kalau ada.
- [x] **Step 6: Commit** `git commit -m "Record the two-column sidebar in the design"`

**Catatan**

- `NailLogo` berada di berkasnya sendiri, `Kit/NailLogo.swift`, bukan di `NailMark.swift`.
- Permukaan logo lebih terang daripada `Theme.base` yang tertulis di rencana, karena huruf N terlalu samar.
- Angka di ikon Butuh Anda dibuat lebih kecil.
- Pantulan penanda dibatasi 8 poin melewati tujuan (`LiquidSpan.bounce`). Tanpa batas, lompatan dari Dashboard ke Setting menggepengkan penanda dan membawanya keluar kapsul. Ujung belakang penanda sekarang juga memantul lebih pendek pada lompatan di atas kira-kira 100 poin.
- Langkah 1 dan 2 dijalankan dari salinan bersih kode akhir (`27b3189`) yang dibangun sebagai "Nail Uji", bukan dari `build/Nail.app`, supaya app dan setelan pemilik tidak tersentuh. Ketiga pemeriksaan dan 72 foto keluar dengan 0; foto layar yang memuat sidebar sudah dilihat dalam terang dan gelap.
- Langkah 3 selesai sebagian di jendela "Nail Uji". Terbukti: tidak ada nama menu yang menempel saat dibuka, menu "Setting…" membuka kembali jendela yang tertutup, setelan tetap setelah app dibuka lagi, dan membuka Setting saat alur belum disimpan memunculkan pertanyaan. Belum dicoba: nama menu lewat kursor dan Tab, serta ⌘, dari keyboard.
- Langkah 4 belum dikerjakan karena macOS menolak perekaman layar. Satu foto dari lompatan Setting ke Alur menunjukkan penanda tetap di dalam kapsul.
