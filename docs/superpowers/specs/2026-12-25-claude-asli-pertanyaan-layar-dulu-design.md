# Claude asli, pertanyaan berpilihan, dan layar dulu

Status: disetujui pemilik pada 2026-12-25
Melanjutkan [rancangan utama Nail](2026-12-23-nail-agent-workflow-app-design.md), bagian 5, 6, 7, 9, dan langkah 2 di bagian 12.

## 1. Maksud

Pemilik membandingkan Nail dengan bikinpakeai.com, lalu memilih mengerjakan tiga hal:

1. **Claude asli** untuk tahap depan. Sekarang Claude, Codex, dan Hermes di Nail masih agent contoh.
2. **Pertanyaan berpilihan** di tahap percakapan, supaya menjawab cukup dengan klik.
3. **Layar dulu**: ticket yang membuat tampilan dikerjakan lebih awal dengan data tiruan.

**Berhasil kalau** pemilik membawa satu ide nyata dari Brainstorm sampai rencana ticket dengan Claude, tanpa membuka terminal, dan dokumennya ada di `docs/ai/` project itu.

**Gagal walaupun jalan kalau** pekerjaan nyata terlihat "selesai" atau "digabung" padahal kodenya dikerjakan agent contoh.

**Tidak termasuk:** Develop, Test, Review, Coba, dan Catat dengan Claude, worktree, izin perintah, Codex, Hermes, serta tahap Cari penyebab (perlu menjalankan perintah di worktree). Semuanya tetap di langkah berikutnya.

## 2. Pendekatan

| Pendekatan | Untung | Rugi |
|---|---|---|
| **Satu proses `claude -p` per giliran, hasil dibatasi JSON schema (disarankan)** | Tidak ada proses yang menggantung; bentuk hasil diperiksa CLI; cocok dengan `AgentAdapter` sekarang | Ada jeda mulai proses di tiap giliran |
| Satu proses hidup selama percakapan | Balasan berikutnya bisa lebih cepat | Harus mengurus proses mati, app ditutup, dan Mac tidur |
| Agent menulis Markdown, Nail mengurai pertanyaan dan ticketnya | Tidak perlu schema | Mudah rusak kalau formatnya sedikit berbeda |

## 3. Yang sudah dibuktikan

Diuji 25 Desember 2026 di Mac pemilik, Claude Code 2.1.348, model Haiku, dua giliran:

- `--safe-mode --strict-mcp-config` tetap memakai login langganan, dan tidak ada server MCP yang termuat.
- `--tools "Read,Glob,Grep"` membuat alat yang tersedia hanya tiga itu dan `StructuredOutput`.
- `--json-schema` bersama `stream-json` mengisi `structured_output` di kejadian `result`.
- `--session-id` lalu `--resume` melanjutkan percakapan yang sama.

Kejadian awal masih mencantumkan 23 skill dan 8 plugin. Alat Skill tidak tersedia, jadi agent tidak bisa memanggilnya, tetapi apakah plugin itu punya pengaruh lain belum diperiksa.

Diuji sesudahnya, saat membangun `ClaudeAdapter`:

- Prompt lewat stdin diterima, dan pencarian web jalan tanpa permintaan izin.
- Membaca file di luar folder project ditolak. Isi `.env`, juga di subfolder, tidak bisa dibaca lewat `Read` maupun `Grep`.
- Belum login dikenali dari kode galat `authentication_failed`.

**Belum pernah dilihat langsung:** keluaran saat kuota habis. `ClaudeAdapter` mengikuti kode di dokumentasi resmi (`rate_limit`, atau status batas `rejected`).

## 4. Claude asli

**Kapan dipakai.** Project yang memiliki folder memakai Claude. Project contoh tetap memakai agent contoh. Tidak ada sakelar tambahan.

**Menjalankan.** `ClaudeAdapter` di `NailCore` menjalankan `claude` di folder project dengan opsi di bagian 3, ditambah `WebSearch` dan `--permission-prompts none`. Prompt dan isi dokumen dikirim lewat stdin, supaya tidak terlihat di daftar proses. Membatalkan tahap menghentikan prosesnya.

**Isi prompt.** Skill tahap, `RULES.md` kalau ada, permintaan pemilik, dokumen yang disebut `Stage.inputs`, lalu komentar revisi. `CLAUDE.md` pribadi tidak ikut terbaca, sesuai rancangan utama.

**Hasil per jenis tahap**

| Jenis | Isi JSON |
|---|---|
| Percakapan | `reply`, `draft`, `questions` |
| Dokumen | `text` |
| Desain UI | `text`, `screens` (nama, HTML, lebar ponsel atau desktop) |
| Pecah ticket | `tickets`, `specPoints` |

**Kegagalan** memakai `AgentFailure` yang sudah ada: belum terpasang, belum login, kuota habis, terputus. Pesan yang tidak dikenali ditampilkan apa adanya. Tidak ada pengulangan otomatis.

**Menambah project.** Pemilik memilih folder. Nail menyimpan nama dan lokasinya, dan tidak menulis apa pun ke folder itu sampai ada dokumen pertama.

**Dokumen.** Nail menulis `docs/ai/<pekerjaan>/NN-<tahap>.md` dan `tickets/T01-*.md`. Kalau file di disk berubah sejak Nail terakhir menulisnya, Nail tidak menimpanya dan bertanya dulu.

**Penyimpanan.** Status pekerjaan, percakapan, komentar, dan id sesi disimpan di `~/Library/Application Support/com.julianreza.nail/`. Tahap yang sedang berjalan saat app ditutup menjadi "Agent berhenti sebelum selesai" dengan pilihan Ulangi.

**Batas di tahap Ticket.** Pekerjaan nyata berhenti di rencana ticket. Tombol Setujui diganti keterangan "Rencana tersimpan. Develop dengan Claude menyusul." Tanpa batas ini, `FakeOperations` akan menandai ticket sebagai digabung padahal tidak ada kode yang dibuat. Pekerjaan yang berhenti di sini tidak dihitung sebagai "Butuh Anda", dan bisa diteruskan setelah Develop tersedia.

Alur yang bisa dimulai di project nyata: **Fitur baru** dan **Matangkan ide**. Perbaiki bug dan Perubahan kecil terlihat, tetapi tidak bisa dipilih dan alasannya ditampilkan. Pilihan agent hanya Claude, ditambah Stitch untuk Desain UI. Di project nyata Stitch juga menerima isi dokumen, karena dokumennya bukan contoh lagi.

## 5. Pertanyaan berpilihan

```
┌ Claude ────────────────────────────────────────────┐
│ Dua hal dulu supaya arahnya jelas.                 │
│                                                    │
│ 1. Siapa yang memakai app ini setiap hari?         │
│    ( Saya sendiri )  ( Karyawan )  ( Pelanggan )   │
│    [ Jawaban lain...                          ]    │
│                                                    │
│ 2. Data penjualan masuk dari mana?                 │
│    ( Diketik )  ( Impor file )  ( Otomatis )       │
│    [ Jawaban lain...                          ]    │
│                                       [ Kirim ]    │
└────────────────────────────────────────────────────┘
```

- **Brainstorm** boleh mengajukan sampai 3 pertanyaan sekaligus, masing-masing 2 sampai 4 pilihan. **Grill me** tetap satu pertanyaan tajam setiap kali, juga boleh berpilihan.
- Setiap pertanyaan memiliki satu jawaban: satu pilihan atau teks sendiri. Pertanyaan boleh dikosongkan, asal minimal satu dijawab.
- Kirim menggabungkan jawabannya menjadi satu pesan biasa, jadi riwayatnya tetap terbaca dan agent menerima pertanyaan beserta jawabannya.
- Kotak ketik biasa tetap ada. Mengirim lewat sana menutup kartu pertanyaan.
- Agent boleh tidak bertanya lagi. Tombol Lanjut tetap di tangan pemilik.
- Pilihan yang belum dikirim tidak hilang saat pindah layar, sama seperti teks yang sedang diketik.
- Pilihan yang dipilih cekung dan memakai aksen hijau laut, sesuai gaya Nail.

Demo memakai kartu yang sama, jadi tampilannya bisa dinilai tanpa kuota.

## 6. Layar dulu

- Ticket mendapat penanda **Layar**: membuat tampilan yang bisa dibuka dengan data tiruan, tanpa database atau API.
- Skill Ticket meminta satu ticket Layar per halaman, bukan per komponen. Ticket sesudahnya membuat datanya **dan** menyambungkannya ke layar itu, sehingga data tiruan pasti diganti dan jumlah ticket tidak membengkak.
- Peta ticket menampilkan label "Layar" di kartunya.
- Rencana mendapat peringatan, bukan larangan, kalau ticket Layar menunggu ticket yang bukan Layar.
- Pekerjaan tanpa tampilan tidak memiliki ticket Layar, dan tidak ada peringatan.

**Batas:** langkah ini baru mengatur urutannya. Membuka hasil layar sebelum semua ticket selesai memerlukan branch pekerjaan yang nyata, jadi tombolnya ikut langkah Develop. Tahap Coba yang sekarang baru terbuka setelah semua ticket selesai.

## 7. Urutan pengerjaan

1. Pertanyaan berpilihan dan penanda Layar, hidup di demo. **Berhenti:** pemilik menilai kartunya.
2. `ClaudeAdapter`, dimulai dari hal yang belum dibuktikan di bagian 3.
3. Tambah project, dokumen di `docs/ai/`, dan penyimpanan status.
4. Skill bawaan untuk Brainstorm, Grill me, Spec, Desain UI, dan Ticket.
5. Satu pekerjaan nyata dari ide sampai rencana ticket.

## 8. Pengujian

- `ClaudeAdapter` diuji dengan rekaman `stream-json` dan program pengganti `claude`, tanpa kuota: hasil tiap jenis tahap, JSON yang tidak lengkap, proses mati, dan pembatalan.
- Dokumen dan penyimpanan diuji dengan folder sementara, termasuk file yang diubah dari luar dan app yang ditutup saat tahap berjalan.
- Tes memastikan pekerjaan nyata tidak bisa melewati tahap Ticket.
- Uji nyata dengan Claude dijalankan manual dan sedikit, karena langganan pemilik Pro dan kuotanya dipakai bersama Claude Code.

## 9. Keputusan perancang, boleh dikoreksi

- Project berfolder memakai Claude; project contoh tetap contoh.
- Pekerjaan nyata berhenti di Ticket sampai Develop tersedia.
- Ticket Layar yang menunggu ticket lain hanya diperingatkan, tidak ditahan.
- Model mengikuti `Stage.model`; kalau kosong, mengikuti bawaan Claude Code.
