# Pertanyaan Berpilihan dan Penanda Layar Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Pemilik bisa menjawab agent dengan klik dan melihat ticket mana yang membuat layar, semuanya hidup di demo.

**Architecture:** Bentuk pertanyaan dan penyusunan jawabannya ada di `NailCore`, jadi `ClaudeAdapter` nanti tinggal mengisinya. `JobRunner` menyimpan pertanyaan yang belum dijawab; `NailApp` menampilkan kartunya. Penanda Layar adalah satu properti di `Ticket` dan satu peringatan di `checkTicketPlan`.

**Tech Stack:** Swift 6, SwiftUI, Swift Testing.

**Spec:** `docs/superpowers/specs/2026-12-25-claude-asli-pertanyaan-layar-dulu-design.md`, bagian 5, 6, dan langkah 1 di bagian 7.

**Rencana berikutnya, ditulis setelah pemilik menilai kartunya:** `ClaudeAdapter`; project, dokumen, dan penyimpanan; skill bawaan; satu pekerjaan nyata.

## Global Constraints

- `NailCore` tidak mengimpor framework UI Apple. Tanpa dependency pihak ketiga.
- Bahasa UI Indonesia. Pilihan yang aktif cekung dan memakai aksen hijau laut (`Theme.coral`).
- Paling banyak 3 pertanyaan sekaligus, masing-masing paling banyak 4 pilihan.
- Setiap pertanyaan punya satu jawaban: satu pilihan atau teks sendiri. Boleh kosong, asal minimal satu dijawab.
- Ticket Layar yang menunggu ticket bukan Layar hanya diperingatkan, tidak ditahan.

## Review Focus

1. Agent mengirim pilihan kosong, dobel, atau terlalu banyak: dirapikan, tidak merusak kartu. → Task 1
2. Pemilik menjawab lewat kotak ketik biasa: kartunya tertutup, jawaban lama tidak ikut ke pertanyaan berikutnya. → Task 1 dan 3
3. Pilihan panjang di jendela sempit: turun baris, tidak keluar dari kartu. → Task 3
4. Pesan ditolak karena agent masih menjawab: pertanyaan tetap ada. → Task 1
5. Ticket Layar menunggu ticket yang tidak ada: hanya kesalahan ketergantungannya yang muncul. → Task 2

### Task 1: Pertanyaan di NailCore

**Files:** Create `Sources/NailCore/Questions.swift`, `Tests/NailCoreTests/QuestionsTests.swift`; Modify `Agent.swift`, `JobRunner.swift`, `Demo/DemoData.swift`

**Interfaces (Produces):**
- `struct AgentQuestion { let text: String; let options: [String]; init(_ text: String, options: [String]) }`
- `AgentQuestion.cleaned(_ questions: [AgentQuestion]) -> [AgentQuestion]`
- `enum QuestionAnswer { case option(String), own(String) }` dengan `value: String`
- `questionReply(_ questions: [AgentQuestion], answers: [Int: QuestionAnswer]) -> String?`
- `AgentResult.conversation(reply:draft:questions:)`, `questions` default kosong
- `JobRunner.questions: [String: [AgentQuestion]]`, menurut id tahap

- [x] Tulis tes di `QuestionsTests.swift`, jalankan `./scripts/test.sh`, pastikan gagal.
- [x] Implementasikan. `say` yang diterima mengosongkan pertanyaan tahap itu.
- [x] Demo: Brainstorm baru mengajukan 3 pertanyaan, Grill me 1; "Laporan bulanan" langsung punya 1.
- [x] Tes lulus.

### Task 2: Penanda Layar di NailCore

**Files:** Modify `Ticket.swift`, `Demo/DemoData.swift`; Test `TicketTests.swift`

**Interfaces (Produces):** `Ticket.isScreen: Bool` (default `false`, parameter terakhir `init`), `TicketPlanIssue.screenWaits(ticket: String, dependency: String)` dengan `blocksApproval == false`

- [x] Tulis tes, pastikan gagal, implementasikan, pastikan lulus.
- [x] Demo: T02 menjadi ticket Layar dengan data tiruan; T04 menyambungkan data aslinya.

### Task 3: Tampilan

**Files:** Create `Sources/NailApp/Views/QuestionCard.swift`; Modify `ConversationView.swift`, `AppModel.swift`, `Kit/KitFlow.swift`, `TicketPlanView.swift`, `Snapshots.swift`, `NailApp.swift`

- [x] `AppModel` menyimpan jawaban sementara per pekerjaan dan tahap bersama pertanyaannya; pertanyaan berbeda berarti jawaban kosong.
- [x] `QuestionCard` di atas kotak ketik; `KitFlow` membatasi lebar isi ke lebar barisnya.
- [x] Label "Layar" di kartu Peta ticket dan rinciannya.
- [x] Foto `pertanyaan` dan `pertanyaan-sempit`; pemeriksaan klik di `NailApp.swift`.
- [x] Bangun app, jalankan pemeriksaan, lihat foto terang dan gelap.
