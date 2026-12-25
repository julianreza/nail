# Project Nyata Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Pemilik memilih folder project, lalu Claude asli mengerjakan pekerjaannya sampai rencana ticket, dengan dokumen di `docs/ai/` dan status yang tetap ada setelah Nail ditutup.

**Architecture:** `Job.folder` membedakan pekerjaan nyata dari contoh, dan `Job` sendiri yang menolak melewati rencana ticket. `DocumentFiles` menulis dokumen dan mengenali file yang diubah dari luar. `JobStore` menyimpan `SavedJob` per pekerjaan. `AppModel` memasangkan folder dengan `ClaudeAdapter` dan menyimpan setiap perubahan.

**Tech Stack:** Swift 6, Foundation, Observation, SwiftUI, Swift Testing.

**Spec:** `docs/superpowers/specs/2026-12-25-claude-asli-pertanyaan-layar-dulu-design.md`, bagian 4 dan 8.

**Tidak termasuk:** isi skill (langkah 4), menyimpan jadwal dan alur buatan, menghapus pekerjaan, commit `docs/ai/`.

## Global Constraints

- `NailCore` tanpa framework UI Apple dan tanpa dependency pihak ketiga.
- Di folder project, Nail hanya menulis ke `docs/ai/`, dan tidak menulis apa pun sebelum ada dokumen pertama.
- File yang berubah di disk tidak pernah ditimpa tanpa jawaban pemilik.
- Aturan bersama dibaca dari `docs/ai/RULES.md`.
- Tes otomatis tidak memanggil Claude dan tidak menyentuh `~/Library/Application Support/com.julianreza.nail/`.

## Review Focus

1. Dokumen diedit di editor lain, lalu pemilik menyetujui di Nail: Nail bertanya dulu, dan tahap berikutnya tidak membaca versi lama. → Task 1
2. App ditutup saat Claude bekerja: prosesnya berhenti, dan saat dibuka lagi tahapnya bisa diulang tanpa kehilangan pesan pemilik. → Task 2 dan 3
3. Sesi Claude sudah tidak ada: Ulangi memulai sesi baru dengan isi chat. → Task 2
4. Dua project bernama sama, atau sama dengan project contoh: tidak tercampur. → Task 3
5. Alur diubah di tengah jalan, atau dimulai langsung di Kerja: pekerjaan nyata tetap tidak menjalankan ticket. → Task 1

### Task 1: Batas di rencana ticket dan dokumen di folder

**Files:** Create `Sources/NailCore/ProjectFolder.swift`, `Sources/NailCore/DocumentFiles.swift`; Modify `Job.swift`, `Presentation.swift`; Test `Tests/NailCoreTests/ProjectTests.swift`

**Interfaces (Produces):** `ProjectFolder(name:path:)`, `Workflow.folderIssue: String?`, `Job.folder: String?`, `Job.isPlanSaved: Bool`, `DocumentFiles.sync(_:in:) throws -> [FileConflict]`

- [x] Tes gagal dulu, implementasi, tes lulus.

### Task 2: Status tersimpan

**Files:** Create `Sources/NailCore/JobStore.swift`; Modify `JobRunner.swift`, `JobMachine.swift`, `Claude/ClaudeReader.swift`, `Claude/ClaudeAdapter.swift`; Test `ProjectTests.swift`, `ClaudeTests.swift`

**Interfaces (Produces):** `JobRunner.saved: SavedJob`, `JobRunner(saved:adapters:slots:operations:)`, `JobRunner.syncFiles()`, `.resolve(_:useFile:)`, `.stopAll()`, `JobStore(directory:)` dengan `load()`, `save(_: SavedJob)`, `save(_: [ProjectFolder])`, `AgentFailure.sessionLost`

- [x] Tes gagal dulu, implementasi, tes lulus.

### Task 3: Sambungkan ke layar

**Files:** Create `Sources/NailApp/AppProjects.swift`; Modify `AppModel.swift`, `AppFeatures.swift`, `NailApp.swift`, `NewJobSheet.swift`, `JobView.swift`, `ConversationView.swift`, `WorkflowEditorView.swift`, `StageInspector.swift`, `SettingsScreen.swift`, `Snapshots.swift`

- [x] Pilih folder di Pekerjaan baru; alur yang belum didukung terkunci dengan alasannya.
- [x] Baris "Rencana tersimpan" dan kartu file yang berubah.
- [x] Pemeriksaan klik di `--features-verify`, dan foto layar.

### Task 4: Uji nyata

- [x] `--project-verify <folder>` membawa satu ide dari Brainstorm sampai rencana ticket dengan Haiku lewat jalur app, menutup dan membuka lagi statusnya, lalu memeriksa file di `docs/ai/`.
