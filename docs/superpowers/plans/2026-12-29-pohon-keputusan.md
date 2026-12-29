# Pohon Keputusan Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Pertanyaan agent di Brainstorm dan Grill me tampil sebagai pohon: pertanyaan, pilihan, lalu akibat tiap pilihan.

**Architecture:** `NailCore` menyimpan alasan dan akibat di `AgentQuestion`, serta menyusun cabang dan ringkasan papan sebagai fungsi murni yang bisa dites. `NailApp` menggambar pohon, latar cair, dan panel percakapan sebagai tampilan terpisah. `ConversationView` hanya merangkainya.

**Tech Stack:** Swift 6.2, SwiftUI (macOS 26), Swift Testing. Tanpa dependency baru.

**Spec:** `docs/superpowers/specs/2026-12-29-pohon-keputusan-design.md`, beserta dua gambar di sebelahnya.

## Global Constraints

- `why` dan `effects` boleh tidak ada saat dibaca. Versi data tidak naik dan tidak ada migrasi Supabase.
- `AgentQuestion.options` tetap `[String]`, dan bunyi jawaban yang dikirim ke agent tidak berubah.
- Paling banyak 3 pertanyaan, 4 pilihan per pertanyaan, dan 2 akibat per pilihan.
- Pohon berubah tegak kalau lebar isi kurang dari 900 titik.
- Latar paling banyak 30 gambar per detik; berhenti saat jendela tidak aktif, Reduce Motion, dan `Capture.isOffscreen`. Biru hanya dipakai di latar ini, dan oren tidak dipakai.
- Kontras teks minimal 4,5 banding 1, termasuk cabang yang meredup. Teks selalu di atas kartu.
- Maskot tetap hanya di judul halaman. Tidak ada kode Affect UI yang disalin.
- Teks app berbahasa Indonesia, dengan kata yang sama seperti di spec.
- Tes lewat `scripts/test.sh`, app lewat `scripts/make-app.sh`. Jangan menjalankan dua build bersamaan di folder yang sama.
- App dicoba dengan `--data <folder sementara>`, bukan data pemilik.
- Kerja di worktree dan branch `claude/pohon-keputusan`, commit per task. Push, merge, pemasangan ke Nail asli, dan uji Claude asli menunggu izin pemilik.

## Review Focus

1. Percakapan yang sudah berjalan dilanjutkan dengan `--resume` dan tidak menerima petunjuk baru: akibatnya tetap diminta, lewat `description` di schema. → Task 1
2. Agent sendiri menulis pilihan "Terserah agent": tidak muncul dua kali. → Task 2
3. Angka diketik di "Tulis sendiri" atau kotak pesan: masuk sebagai teks, tidak memilih cabang. → Task 4
4. Pemilik mengetik jawaban sendiri, pindah pertanyaan atau layar, lalu kembali: teksnya masih ada dan tidak pindah ke pertanyaan lain. → Task 4
5. Agent selesai menjawab saat panel percakapan terbuka dan pesan sedang diketik: teks tidak hilang dan panel tidak tertutup sendiri. → Task 5

## File Structure

| File | Tanggung jawab |
|---|---|
| `Sources/NailCore/Questions.swift` | Data pertanyaan dan perapiannya |
| `Sources/NailCore/DecisionTree.swift` (baru) | Menyusun cabang dari pertanyaan |
| `Sources/NailCore/IdeaBoard.swift` | Ditambah ringkasan empat kartu |
| `Sources/NailCore/Claude/ClaudeCommand.swift`, `ClaudeReader.swift` | Schema, petunjuk, pembacaan |
| `Sources/NailCloud/CloudRows.swift` | `why` dan `effects` di `items` |
| `Sources/NailApp/Views/LagoonBackground.swift` (baru) | Latar cair |
| `Sources/NailApp/Views/DecisionTreeView.swift` (baru, menggantikan `QuestionCard.swift`) | Pohon, garis, papan ketik |
| `Sources/NailApp/Views/IdeaSummaryStrip.swift` (baru) | Papan ide ringkas |
| `Sources/NailApp/Views/ChatDrawer.swift` (baru) | Panel percakapan |
| `Sources/NailApp/Views/ConversationView.swift` | Merangkai semuanya dan keadaannya |

---

### Task 1: Alasan dan akibat dari agent sampai Supabase

**Files:**
- Modify: `Questions.swift`, `ClaudeCommand.swift`, `ClaudeReader.swift`, `CloudRows.swift`, `Demo/DemoData.swift`, `Resources/skills/{brainstorm,grill}/SKILL.md`
- Test: `Tests/NailCoreTests/{QuestionsTests,ClaudeTests}.swift`, `Tests/NailCloudTests/CloudRowsTests.swift`

**Interfaces:**
- Produces: `AgentQuestion.init(_ text: String, why: String? = nil, options: [String], effects: [String: [String]] = [:])`, `let why: String?`, `let effects: [String: [String]]`, `static let maxEffects = 2`

- [ ] **Step 1: Tulis tes yang gagal**

```swift
@Test func oldQuestionsStillOpen() throws {
    let old = try JSONDecoder().decode(AgentQuestion.self, from: Data(#"{"text":"Siapa?","options":["Saya"]}"#.utf8))
    #expect(old == AgentQuestion("Siapa?", options: ["Saya"]))
}

@Test func effectsAreCleaned() {
    let cleaned = AgentQuestion.cleaned([AgentQuestion(
        "Siapa?", why: "  ", options: [" Kasir ", "Pembeli", "A", "B", "Kelima"],
        effects: [" Kasir ": [" Layar cepat ", "", "kasir", "Tanpa ponsel", "Ketiga"], "Kelima": ["X"], "Asing": ["Y"]])])
    #expect(cleaned[0].why == nil)
    #expect(cleaned[0].effects == ["Kasir": ["Layar cepat", "Tanpa ponsel"]])
}
```

Di `ClaudeTests`: balasan `{"text":"Siapa?","why":"Menentukan layar","options":[{"text":"Saya","effects":["Tanpa login"]}]}` menjadi `AgentQuestion("Siapa?", why: "Menentukan layar", options: ["Saya"], effects: ["Saya": ["Tanpa login"]])`. Ubah fixture lama ke bentuk baru. Tambah `conversationSchemaExplainsEffects`: schema percakapan memuat `"description"` untuk `why` dan `effects`.

Di `CloudRowsTests`: pertanyaan lama tetap menghasilkan `[{"options":["Saya"],"text":"Siapa?"}]`. Pertanyaan dengan akibat menghasilkan `[{"effects":[["Tanpa login"],[]],"options":["Saya","Kasir"],"text":"Siapa?","why":"Menentukan layar"}]`. Karakter NUL di alasan dan akibat ikut dibuang.

- [ ] **Step 2: Jalankan** `scripts/test.sh --filter "QuestionsTests|ClaudeTests|CloudRowsTests"`. Expected: gagal dibangun karena `why` belum ada.
- [ ] **Step 3: Ubah `AgentQuestion`.** `init(from:)` memakai `decodeIfPresent`; `effects` kosong tidak ditulis saat disimpan. `cleaned` mencocokkan akibat dengan pilihan yang sudah dirapikan, dan membandingkan akibat dengan pilihannya tanpa membedakan huruf besar.
- [ ] **Step 4: Ubah schema dan pembacanya.** `questions[].required` menjadi `text, why, options`; tiap pilihan `{text, effects}`, `effects` `maxItems` 2. Isi `description`:
  - `why`: "Satu kalimat: mengapa jawaban ini penting."
  - `effects`: "Satu atau dua akibat memilih ini, masing-masing paling panjang sepuluh kata. Sebut yang berubah bagi pemakai atau pengerjaan, dan ruginya kalau ada. Jangan mengulang pilihannya."
  - Kalimat `questions` di `instructions(for:)` menjadi: "dan `questions` dengan pertanyaan berikutnya, alasannya, dan 2 sampai 4 pilihan jawaban singkat beserta akibat masing-masing".
- [ ] **Step 5: Ubah kedua SKILL.md**, bagian Bertanya. Tambahkan aturan `effects` di atas dan satu contoh: pilihan "Kasir" berakibat "Layar transaksi dibuat lebih dulu", bukan "Kasir yang memakainya". Di grill, "harga" dan pekerjaan besar sebuah pilihan ditulis di `effects`, bukan di teks pilihannya.
- [ ] **Step 6: Ubah `CloudRows.swift`.** `effects` berupa daftar sejajar urutan `options`, supaya teks pilihan tidak menjadi kunci JSON. `why` dan `effects` tidak ditulis kalau kosong.
- [ ] **Step 7: Isi `why` dan `effects`** di semua pertanyaan `DemoData.questions(for:)`.
- [ ] **Step 8: Jalankan** `scripts/test.sh`. Expected: semua lulus.
- [ ] **Step 9: Commit** `Let the agent say why it asks and what each choice leads to`

### Task 2: Cabang dan ringkasan papan

**Files:**
- Create: `Sources/NailCore/DecisionTree.swift`, `Tests/NailCoreTests/DecisionTreeTests.swift`
- Modify: `Sources/NailCore/IdeaBoard.swift`, `Tests/NailCoreTests/IdeaBoardTests.swift`

**Interfaces:**
- Consumes: `AgentQuestion.effects` dari Task 1
- Produces:

```swift
public struct DecisionBranch: Identifiable, Equatable, Sendable {
    public enum Kind: Equatable, Sendable { case option, noPreference, own }
    public let number: Int          // mulai 1; juga tombol angkanya
    public let kind: Kind
    public let title: String
    public let effects: [String]
    public let isSuggested: Bool
    public var id: Int { number }
    public static let noPreference = "Terserah agent"
}
extension AgentQuestion {
    public var hasEffects: Bool { get }
    public func branches(marksSuggestion: Bool) -> [DecisionBranch]
}
extension IdeaBoard {
    public struct Summary: Equatable, Sendable {
        public enum Kind: Equatable, Sendable { case build, decisions, assumptions, open }
        public let kind: Kind; public let items: [String]; public let total: Int
    }
    public var summary: [Summary] { get }
}
```

- [ ] **Step 1: Tulis tes yang gagal**

```swift
@Test func branchesEndWithTheOwnersWayOut() {
    let branches = AgentQuestion("Siapa?", options: ["Kasir", "Pembeli"], effects: ["Kasir": ["Layar cepat"]])
        .branches(marksSuggestion: true)
    #expect(branches.map(\.title) == ["Kasir", "Pembeli", "Terserah agent", "Tulis sendiri"])
    #expect(branches.map(\.number) == [1, 2, 3, 4])
    #expect(branches.map(\.isSuggested) == [true, false, false, false])
    #expect(branches[0].effects == ["Layar cepat"])
    #expect(branches[2].effects == ["Agent memilih dan mencatat alasannya"])
}

@Test func agentsOwnNoPreferenceIsNotRepeated() {
    let branches = AgentQuestion("Siapa?", options: ["Kasir", "Terserah agent"]).branches(marksSuggestion: true)
    #expect(branches.map(\.kind) == [.option, .noPreference, .own])
}

@Test func questionWithoutChoices() {
    let question = AgentQuestion("Siapa?", options: [])
    #expect(question.branches(marksSuggestion: true).map(\.kind) == [.noPreference, .own])
    #expect(!question.hasEffects)
}
```

Saran hanya ditandai kalau ada lebih dari satu pilihan agent. Untuk `IdeaBoardTests`: `summaryShowsTwoItemsAndTheCount` (tiga keputusan menjadi dua butir, `total` 3), `emptyCardsAreLeftOut`, dan urutannya build, decisions, assumptions, open.

- [ ] **Step 2: Jalankan** `scripts/test.sh --filter "DecisionTreeTests|IdeaBoardTests"`. Expected: gagal dibangun.
- [ ] **Step 3: Buat kedua fungsi.** `hasEffects` hanya menghitung akibat dari agent. `build` satu butir dari `board.build`.
- [ ] **Step 4: Jalankan lagi.** Expected: lulus.
- [ ] **Step 5: Commit** `Lay out a question as branches and the board as four cards`

### Task 3: Latar cair

**Files:**
- Create: `Sources/NailApp/Views/LagoonBackground.swift`
- Modify: `Sources/NailApp/Theme.swift`, `Sources/NailApp/Snapshots.swift`

**Interfaces:**
- Produces: `struct LagoonBackground: View { init() }`, mengisi ruang yang diberikan; `Theme.lagoon: [Color]` (9 warna, terang dan gelap)

- [ ] **Step 1: Tambah foto** `latar-cair` (1100 × 520).
- [ ] **Step 2: Buat latar** dengan `MeshGradient` 3 × 3 di dalam `TimelineView`. Titik tepi tetap; titik tengah dan titik tengah sisi bergeser paling jauh 0,12 dengan putaran 14 sampai 22 detik. Syarat jeda: `reduceMotion || Capture.isOffscreen || !appearsActive`. Foto memakai waktu tetap supaya hasilnya selalu sama.
- [ ] **Step 3: Jalankan** `scripts/make-app.sh && build/Nail.app/Contents/MacOS/NailApp --snapshot build/foto latar-cair`. Expected: foto terang dan gelap mirip latar di gambar spec.
- [ ] **Step 4: Commit** `Draw the calm lagoon behind the decision tree`

### Task 4: Pohon keputusan

**Files:**
- Create: `Sources/NailApp/Views/DecisionTreeView.swift`
- Delete: `Sources/NailApp/Views/QuestionCard.swift`
- Modify: `ConversationView.swift` (pemanggilnya saja), `Snapshots.swift`

**Interfaces:**
- Consumes: `branches(marksSuggestion:)`, `hasEffects`, `LagoonBackground`
- Produces:

```swift
struct DecisionTreeView: View {
    init(questions: [AgentQuestion], answers: Binding<[Int: QuestionAnswer]>, marksSuggestion: Bool,
         status: AgentStatus, reply: String?, isLocked: Bool, send: @escaping () -> Void)
}
struct AgentStatus: Equatable { var text: String; var since: Date?; var isWorking: Bool }
```

- [ ] **Step 1: Tambah foto** pada lebar 1440 dan 1000, terang dan gelap: `pohon` (satu dipilih), `pohon-kosong`, `pohon-tulis-sendiri`, `pohon-tanpa-akibat`, `pohon-tanpa-pilihan`, `pohon-bekerja`, dan `pohon-panjang` (pilihan 140 huruf, enam cabang). `questionDemo` mendapat `why` dan `effects`.
- [ ] **Step 2: Buat susunan lebar.** Panel radius 32 di atas `LagoonBackground`: pil status dan penunjuk "1 dari 3", kartu balasan (tiga baris, "Selengkapnya"), tiga kolom, lalu tombol utama di kanan bawah. Tanpa `hasEffects`, kolom akibat hilang. Pil menghitung lamanya dari `since`.
- [ ] **Step 3: Gambar garis** dari posisi kartu (`anchorPreference`) dengan satu `Canvas` di belakang kartu: putus-putus sebelum dipilih; tebal dan mengalir 0,42 detik setelah dipilih, tanpa gerak saat Reduce Motion. Cabang lain meredup lewat warna kartu, bukan `opacity` teks.
- [ ] **Step 4: Buat susunan tegak** untuk lebar di bawah 900. Akibat muncul di dalam pilihan yang dipilih.
- [ ] **Step 5: Pindahkan perilaku `QuestionCard`** tanpa perubahan: mulai di pertanyaan pertama yang belum dijawab, klik ulang melepas, `Binding` jawaban sendiri mengunci indeksnya, tulis ulang teks kosong tidak melepas pilihan, "Kirim jawaban" mati kalau belum ada jawaban.
- [ ] **Step 6: Papan ketik dan VoiceOver.** `onKeyPress` dipasang di wadah pohon yang bisa difokus, bukan pintasan jendela, sehingga kotak ketik menerima angkanya sendiri. Angka memilih cabang, dan angka cabang "Tulis sendiri" memindahkan kursor ke sana. Return menekan tombol utama. Label pilihan: "<judul>. Akibat: <akibat>", dengan sifat terpilih.
- [ ] **Step 7: Bangun dan foto** dengan filter `pohon`. Expected: tidak ada teks terpotong, garis bertemu tepi kartu. Ukur kontras teks cabang redup dan pil di kedua tema: minimal 4,5.
- [ ] **Step 8: Coba di jendela asli** dengan data contoh: Review Focus 3 dan 4, dan seluruh pohon dijawab tanpa tetikus.
- [ ] **Step 9: Jalankan** `scripts/test.sh`, lalu **commit** `Show the agent's questions as a decision tree`

### Task 5: Papan ringkas, panel percakapan, dan semua keadaan

**Files:**
- Create: `Sources/NailApp/Views/IdeaSummaryStrip.swift`, `Sources/NailApp/Views/ChatDrawer.swift`
- Modify: `ConversationView.swift`, `MarkdownText.swift`, `Snapshots.swift`

**Interfaces:**
- Consumes: `IdeaBoard.summary`, `DecisionTreeView`, `AgentStatus`
- Produces: `IdeaSummaryStrip(summary: [IdeaBoard.Summary], showAll: () -> Void, correct: (() -> Void)?)`, `ChatDrawer(messages: [ChatMessage], agent: AgentID, emptyText: String, isOpen: Binding<Bool>)`

- [ ] **Step 1: Tambah foto:** `brainstorm-pohon`, `brainstorm-bekerja`, `brainstorm-selesai-bertanya`, `brainstorm-percakapan`, `grill-pohon`, pada lebar 1440 dan 1000. Foto lama `percakapan`, `papan-ide-*`, dan `tahap-selesai-percakapan` tetap ada.
- [ ] **Step 2: Papan ringkas.** Empat kartu sebaris, dua kolom di bawah 900. "Lihat semua" menukarnya dengan `IdeaBoardView` dan "Ringkas". "Koreksi" membuka papan lengkap yang sama. Grill dan draf yang tidak terbaca sebagai papan memakai `draftPanel`.
- [ ] **Step 3: Panel percakapan** dari sisi kanan, lebar 420, di atas isi. Tutup lewat tombol, Escape, atau klik di luarnya; Escape di sini didahulukan dari "Kembali ke pekerjaan". Pesan pemilik berwarna hijau laut, balasan agent lewat `MarkdownText` tanpa gelembung. `MarkdownText` ditambah blok kode berpagar tiga backtick.
- [ ] **Step 4: Susun `ConversationView`** menurut tabel 4.4 di spec: panel pohon, papan, lalu kotak pesan dengan "Lihat percakapan" dan pemilih agent.
  - Teks pil saat bekerja: entri terakhir `runner.log[stage.id]`, atau "<nama agent> sedang berpikir". `since` dari `start` milik `RunRecord` tahap ini yang belum selesai.
  - Selama agent bekerja, pertanyaan yang baru dijawab disimpan di `@State` supaya pohonnya memudar, dan terkunci.
  - Tidak ada pertanyaan lagi: panel mengecil menjadi balasan agent, papan lengkap terbuka.
  - `readOnly`: tanpa panel pohon dan kotak pesan.
- [ ] **Step 5: Hapus kode yang tidak dipakai lagi:** `turnCard`, `chatPanel`, `bubble`, dan `showUnsentText`. Kotak pesan sekarang selalu terlihat, jadi teks yang belum dikirim tidak pernah tersembunyi.
- [ ] **Step 6: Bangun, foto, dan coba di jendela asli** dengan data contoh: Brainstorm sampai Grill me sampai Spec, koreksi asumsi saat ada jawaban yang sudah dipilih, ganti agent, agent gagal, dan Review Focus 5.
- [ ] **Step 7: Jalankan** `scripts/test.sh`, lalu **commit** `Rebuild the Brainstorm and Grill screens around the decision tree`

### Task 6: Pemeriksaan akhir

- [ ] **Step 1: Semua foto layar** (`--snapshot build/foto`) dibandingkan dengan sebelum perubahan. Expected: hanya layar percakapan yang berubah.
- [ ] **Step 2: Rekam jendela asli** saat memilih, berganti pertanyaan, dan membuka percakapan. Expected: garis mengalir dan pertanyaan meleleh, tanpa kedip atau lompatan.
- [ ] **Step 3: Ukur CPU** satu menit dengan `top -pid`: pohon diam dibanding dashboard, lalu jendela tidak aktif. Expected: tidak lebih tinggi dari dashboard, dan mendekati 0% saat tidak aktif. Kalau lebih tinggi, turunkan latar ke 15 gambar per detik.
- [ ] **Step 4: Buka salinan data pemilik** dengan `--data`. Expected: semua pekerjaan terbuka, termasuk pertanyaan lama tanpa akibat.
- [ ] **Step 5: Minta izin pemilik,** lalu satu Brainstorm dan satu putaran Grill me dengan Claude asli. Expected: setiap pilihan punya akibat yang tidak mengulang pilihannya. Kalau tidak, perbaiki aturan di Task 1 Step 4 dan 5.
- [ ] **Step 6: Tunjukkan hasilnya ke pemilik,** lalu minta izin terpisah untuk memasang, menggabung, dan push.
