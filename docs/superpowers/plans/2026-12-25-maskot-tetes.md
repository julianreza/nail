# Maskot Tetes Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Memasang Tetes di layar kosong, halaman pekerjaan, dan Butuh Anda.

**Architecture:** Aturan suasana pekerjaan adalah fungsi murni di `NailCore`. Sikap dan gambar Tetes adalah fungsi dari suasana dan waktu, digambar di `Canvas` lewat `Drops.draw`; satu view menyimpan suasana sebelumnya dan mengatur kapan geraknya berhenti.

**Tech Stack:** Swift 6.2, SwiftUI (macOS 26), swift-testing. Tanpa pustaka baru.

**Spec:** `docs/superpowers/specs/2026-12-25-maskot-tetes-design.md`

## Global Constraints

- Ukuran: 160, 112, dan 72 poin; tidak pernah di bawah 56. Paling banyak satu Tetes per layar.
- Lompatan dan lambaian 4,5 detik, lalu tenang. Berhenti saat Nail di belakang; Reduce Motion diam.
- Dilewati pembaca layar, bukan tombol. Teks app bahasa Indonesia.
- Tidak di-commit: pohon kerja dipakai bersama sesi kru agent. `JobView`, `RootView`, dan `Snapshots` disentuh setelah sesi itu selesai.

## Review Focus

- Gagal dan bekerja bersamaan: Gagal menang (Task 1).
- Kuota habis masuk daftar Butuh Anda tetapi bukan keputusan: tetap Diam (Task 1).
- Percakapan yang belum dijawab agent: bukan Butuh Anda (Task 1).
- Suasana berganti dua kali dalam sedetik: badan tidak melompat (Task 2, rekaman).
- Judul pekerjaan sangat panjang di jendela 1000 poin: tombol header tetap utuh (Task 3, foto).

### Task 1: Suasana pekerjaan

**Files:** Create `Sources/NailCore/Mood.swift`; Test `Tests/NailCoreTests/MoodTests.swift`

**Produces:** `enum Mood: Sendable { idle, working, waiting, done, failed }`, `@MainActor func mood(of: JobRunner) -> Mood`

- [x] Tes satu untuk setiap baris tabel keadaan di spec dan tiga baris pertama Review Focus; pastikan gagal.
- [x] Tulis isinya di atas `attention(in:)`; tes lulus.

### Task 2: Komponen Tetes

**Files:** Create `Sources/NailApp/Kit/Tetes.swift`

**Produces:** `Tetes(_ mood: Mood, size: CGFloat, enters: Bool = false, settles: Bool = false, pulse: Int = 0)`. `settles` membuat Selesai berakhir Diam; `pulse` yang berubah mengulang gerak 4,5 detiknya.

- [x] Rapikan contoh di `build/maskot/gerak`, tambahkan versi tenang setiap suasana.

### Task 3: Pasang

**Files:** Modify `Kit/EmptyState.swift`, `Views/DashboardScreen.swift`, `Views/TimelineScreen.swift`, `Views/AttentionView.swift`, `Views/RootView.swift`, `Views/JobView.swift`, `Snapshots.swift`

- [x] `EmptyState(mascot: Mood?, mascotSize: CGFloat)` menggantikan ikon bulat.
- [x] Pasang sesuai tabel di spec, tambahkan foto layar, lalu periksa terang, gelap, dan 1000 poin.
- [x] Rekam pergantian suasana dari jendela yang tampil.

Catatan: tes dan isinya ditulis bersamaan, jadi tahap gagalnya tidak dilihat. Gerak diperiksa di jendela uji kecil yang tampil, bukan rekaman app utuh, karena perekaman layar tidak diizinkan dari sini.
