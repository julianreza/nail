# ClaudeAdapter Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** `NailCore` bisa menjalankan tahap Percakapan, Dokumen, Desain UI, dan Pecah ticket dengan Claude Code asli.

**Architecture:** Satu proses `claude -p` per giliran di folder project. `ClaudeCommand` menyusun opsi, schema, dan prompt; `ClaudeReader` menerjemahkan baris `stream-json` menjadi `AgentEvent`; `ClaudeAdapter` mengurus prosesnya. Dua yang pertama murni, jadi bisa dites tanpa proses.

**Tech Stack:** Swift 6, Foundation `Process`, Swift Testing, Claude Code 2.1.348.

**Spec:** `docs/superpowers/specs/2026-12-25-claude-asli-pertanyaan-layar-dulu-design.md`, bagian 3, 4, 8.

**Tidak termasuk:** memilih folder project, menulis `docs/ai/`, menyimpan status, dan isi rinci skill (langkah 3 dan 4 di spec). App belum memakai adapter ini; hanya `--claude-verify` yang memakainya.

## Hasil uji, 25 Desember 2026

- Prompt lewat stdin diterima.
- `Read` dan `Grep` di luar folder project ditolak otomatis dengan `--permission-prompts none`.
- `Read` pada `.env` ditolak oleh `--disallowedTools`. `Grep` tidak menemukan isinya.
- `WebSearch` jalan tanpa permintaan izin kalau ada di `--allowedTools`.
- Saat gagal, `result` tetap ber-`subtype` `success`; yang benar adalah `is_error`. Proses keluar dengan kode 1.
- Jenis galat ada di `error` pada kejadian `assistant`: `authentication_failed`, `model_not_found`. `rate_limit` diambil dari dokumentasi resmi, belum pernah dilihat langsung.
- Claude menulis jawaban sebagai teks biasa dulu, lalu mengulangnya di `StructuredOutput`. Teks biasa itu harus diabaikan.

## Global Constraints

- `NailCore` tidak mengimpor framework UI Apple, tanpa dependency pihak ketiga, dan tesnya jalan di Linux.
- Nail tidak membaca atau menyimpan kredensial, dan tidak memakai `--bare`.
- `ANTHROPIC_API_KEY` dan `ANTHROPIC_AUTH_TOKEN` tidak diteruskan, supaya yang dipakai selalu langganan.
- Tidak ada pengulangan otomatis. Tidak pernah memakai mode yang melewati izin.
- Tes otomatis tidak memanggil Claude.

## Review Focus

1. Tahap percakapan gagal karena kuota lalu diulang: pesan terakhir pemilik dikirim lagi, tidak hilang. → Task 2
2. Giliran pertama gagal: giliran ulangnya memulai sesi baru, bukan melanjutkan sesi yang tidak pernah ada. → Task 1
3. Pembatalan sebelum atau sesudah proses mulai: prosesnya benar-benar mati. → Task 1
4. Baris keluaran yang tidak dikenal atau terpotong di tengah huruf non-ASCII: diabaikan atau disambung dengan benar. → Task 1
5. App dibuka dari Finder, jadi PATH-nya pendek: `claude` tetap ditemukan. → Task 1

### Task 1: ClaudeAdapter

**Files:** Create `Sources/NailCore/Claude/ClaudeCommand.swift`, `ClaudeReader.swift`, `ClaudeAdapter.swift`; Test `Tests/NailCoreTests/ClaudeTests.swift`

**Interfaces (Produces):**
- `ClaudeAdapter(directory: URL, executable: URL?, rules: @Sendable () -> String?, skill: @Sendable (String) -> String?)`
- `ClaudeAdapter.locate() -> URL?`
- `ClaudeCommand.arguments(for: AgentRequest, newSession: String) -> [String]`
- `ClaudeCommand.prompt(for: AgentRequest, rules: String?, skill: String?) -> String`
- `ClaudeReader(stage: Stage, session: String?)`, `mutating read(_ line: Data) -> [AgentEvent]`, `finish(errorOutput: String) -> AgentEvent?`

- [x] Tulis tes, pastikan gagal, implementasikan, pastikan lulus.

### Task 2: Pesan pemilik tidak hilang saat tahap diulang

**Files:** Modify `Sources/NailCore/JobRunner.swift`; Test `JobRunnerTests.swift`

- [x] Percakapan yang dimulai ulang tanpa pesan baru mengirim lagi pesan terakhir kalau pesan itu milik pemilik.

### Task 3: Uji nyata manual

**Files:** Modify `Sources/NailApp/NailApp.swift`

- [x] `--claude-verify <folder>` menjalankan Brainstorm dua giliran, Spec, dan Ticket dengan Haiku, lalu mencetak LULUS atau GAGAL.
