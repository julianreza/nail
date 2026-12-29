# Develop, Test, dan Review sungguhan

Status: disetujui pemilik 28 Desember 2026, dengan izin hanya untuk situs baru dan commit oleh Nail

Tanda **[usulan]** berarti keputusan perancang yang belum dibahas dengan pemilik. Dasarnya bagian 5, 6, dan 8 di `2026-12-23-nail-agent-workflow-app-design.md`. Yang berbeda dari dokumen itu dikumpulkan di bagian 3.

## 1. Maksud

Pekerjaan nyata di Nail sekarang berhenti di rencana ticket. Setelah rancangan ini dibangun, pemilik menyetujui rencana itu, lalu beberapa ticket dikerjakan Claude bersamaan, dites, direview, dan digabung. Pemilik mencoba hasilnya dan menekan Gabung, tanpa membuka terminal.

Pemilik memilih "langsung lengkap": ketiga tahap dan pengerjaan paralel tersedia sekaligus.

## 2. Tujuan dan batas

**Tujuan**
1. Pekerjaan dengan minimal dua ticket paralel sampai tergabung di branch utama.
2. "Lulus" berarti tes project benar-benar dijalankan Nail, bukan hanya pengakuan agent.
3. File pemilik di luar project tidak bisa diubah, dan branch utama hanya berubah saat pemilik menekan Gabung.
4. Nail yang ditutup atau mati di tengah jalan tidak menghilangkan hasil kerja.

**Termasuk karena tanpanya hasilnya tidak bisa dipakai:** Coba (tes gabungan dan tombol Jalankan), penggabungan akhir, dan Catat sebagai dokumen biasa.

**Bukan bagian ini**
- Alur "Perbaiki bug": tahap Cari penyebab menjalankan perintah sebelum ada ticket. Alur ini tetap ditolak. "Fitur baru" dan "Perubahan kecil" bisa dipakai penuh.
- Usulan perubahan `RULES.md` dari Catat, Codex, Hermes, push ke GitHub, menjawab izin dari HP, dan notifikasi macOS.
- Tes yang mengendalikan browser atau simulator.

**Kegagalan walaupun secara teknis jalan**
- Ticket "lulus" karena agent melemahkan tesnya.
- Pemilik terus-menerus diminta izin untuk hal kecil.
- Kuota habis di tengah jalan dan tiga ticket harus diulang dari nol.
- Penggabungan meninggalkan folder project dalam keadaan setengah jadi.

## 3. Yang berubah dari rancangan awal

| Rancangan awal | Sekarang | Alasan |
|---|---|---|
| Perintah di luar daftar selalu minta izin | Perintah berjalan tanpa bertanya di dalam sandbox. Izin hanya diminta untuk membuka situs baru | Sandbox sudah membatasi yang bisa dirusak. Dengan tiga ticket paralel, bertanya per perintah membuat pemilik terus menunggui |
| Agent melakukan commit di branch ticket | Nail yang commit | Dengan akses commit, agent juga bisa memindahkan branch `main`. Ini terbukti saat diuji |
| Cara agent bertanya ke Nail belum ditentukan | Lewat masukan dan keluaran proses Claude | Terbukti berfungsi, tanpa server tambahan |

## 4. Pendekatan yang dipertimbangkan

| Pendekatan | Kelebihan | Kekurangan |
|---|---|---|
| Satu ticket dulu, paralel belakangan | Lebih cepat dicoba | Sudah ditawarkan; pemilik memilih langsung lengkap |
| **Paralel: worktree per ticket dan sandbox macOS (dipilih)** | Folder pemilik tidak tersentuh, memakai langganan yang ada, tanpa pemasangan tambahan | Beberapa alat pengembang perlu diberi akses khusus |
| Container Docker per ticket | Pemisahan paling kuat | Docker harus terpasang dan berjalan, berat untuk tiga ticket, dan tidak bisa membangun app Mac atau iOS |

## 5. Yang sudah diuji

Diuji 28 Desember 2026 dengan Claude Code 2.1.348, di folder percobaan di luar `/tmp`.

| Yang dicoba | Sandbox biasa | Sandbox ketat (dipakai) |
|---|---|---|
| Menulis di worktree sendiri, `npm test`, port lokal | bisa | bisa |
| Mengambil data npm dengan cache yang diizinkan | bisa | bisa |
| Menulis ke home, folder project, atau worktree lain | ditolak | ditolak |
| Membaca `.env` di folder project dan file pribadi lain | **bisa** | ditolak |
| Commit | bisa | ditolak |
| Memindahkan branch `main` | **bisa** | ditolak |
| Mengubah git config atau memasang hook | ditolak | ditolak |
| `git status` dan `git diff` | bisa | bisa |

- `--permission-prompt-tool stdio` dengan masukan dan keluaran `stream-json` mengirim `control_request` jenis `can_use_tool`. Jawabannya `control_response`: `behavior: allow` dengan `updatedInput`, atau `behavior: deny` dengan `message`. Ini tetap berfungsi bersama `--safe-mode` dan `--json-schema`.
- Situs di luar daftar datang sebagai alat bernama `SandboxNetworkAccess` dengan `input.host`.
- Alat Read, Grep, dan Write tidak dibatasi sandbox. Untuk path di luar worktree, alat itu bertanya dulu, jadi Nail bisa menolaknya.
- Claude Code membuat folder `.claude` di worktree dan di folder project.
- `sandbox-exec` bawaan macOS bisa membatasi perintah yang dijalankan Nail sendiri: menulis hanya di folder tertentu, dan jaringan hanya ke Mac ini.

**Tiga pembuktian di awal pembangunan**, 28 Desember 2026, dengan Claude Code 2.1.348 dan model Haiku:

1. **Proses anak ikut berhenti: terbukti, kecuali untuk sebagian program bawaan macOS.** Server `node` yang dijalankan di depan, lewat Bash latar belakang (`run_in_background`), dan dengan `&` di dalam perintah sama-sama menjawab di port-nya sebelum Claude dihentikan. Setelah `stop()`, ketiga port tertutup dalam 0,3 detik.
   - Server dari `&` sudah lepas dari induk dan grup Claude. Nail mengenalinya dari penanda `NAIL_TURN=<uuid>` di lingkungannya, yang diwarisi semua proses giliran itu, juga di dalam sandbox Claude. Penandanya ikut disimpan, jadi yang tertinggal tetap ditemukan setelah proses utamanya mati.
   - **Tidak tercakup:** macOS menyembunyikan lingkungan program bawaannya. Kalau dinyalakan dengan `&` dan sudah lepas dari induknya, server dari `/usr/bin/ruby`, `/usr/bin/perl`, dan `/usr/bin/nc` tetap hidup. Lingkungan `/bin/sh`, `/bin/bash`, `/bin/zsh`, dan `/bin/sleep` juga tidak terbaca, sehingga skrip shell yang terus menyalakan ulang servernya ikut lolos. `node`, `npm`, dan `/usr/bin/python3 -m http.server` tercakup, begitu juga `node` di dalam shell yang tidak mengulang.
2. **Penolakan baca seluruh home di `sandbox-exec`: terbukti, dengan satu tambahan.** `npm test`, `git status`, dan `swift build --disable-sandbox` berhasil di worktree dengan path berspasi. File lain di home, `.env` di folder project, dan daftar isi home ditolak. Hasilnya sama setelah tulis dibatasi ke worktree, cache, dan folder sementara, dan jaringan ke Mac ini.
   - Deny lalu allow saja tidak cukup: `git` dan `swift` gagal karena folder induknya tidak bisa diperiksa. Setiap folder induk, dari home sampai worktree dan `.git`, perlu `(allow file-read-metadata (literal …))`. Ini tidak membuka daftar isi atau isi filenya.
   - `HOME` harus menunjuk ke cache milik Nail. Dengan `HOME` asli, git berhenti karena `~/.gitconfig` tidak bisa dibaca.
3. **Protokol izin: terbukti.** Jawaban `allow` membuat situsnya terbuka (HTTP 200) dan `deny` menolaknya. Rekamannya di `Tests/NailCoreTests/Fixtures/izin-claude.jsonl`. Isi `message` pada `deny` tidak sampai ke agent untuk izin situs; yang dilihatnya hanya "user denied". Claude Code 2.1.348 juga mengirim permintaan izin `Bash` untuk perintah yang tidak bisa dinilainya sebelum berjalan, misalnya perulangan dan `$?`, walau sandbox menyala. Nail mengizinkannya sendiri, karena perintahnya terbukti tetap berjalan di sandbox. Permintaan dengan `dangerouslyDisableSandbox` ditolak.
   Protokol ini tidak ada di halaman dokumentasi yang dibaca, jadi bisa berubah antarversi. Nail memeriksanya dengan uji kecil saat versi Claude berganti. Kalau tidak cocok, Develop tidak dimulai dan alasannya tampil.

## 6. Menyiapkan project

Sebelum ticket pertama berjalan, kartu "Siapkan project" muncul sekali per project. Nail menebak isinya dan pemilik mengonfirmasi.

```
┌ Siapkan toko ───────────────────────────────────────┐
│ Pasang kebutuhan   npm ci                           │
│ Tes                npm test                         │
│ Jalankan app       npm run dev                      │
│ Situs yang boleh   registry.npmjs.org        [+]    │
│ File ikut disalin  tidak ada                 [+]    │
│ Tes satu per satu  ○                                │
│                          [Coba dulu]  [Simpan]      │
└─────────────────────────────────────────────────────┘
```

- Tebakan awal didukung untuk Node, Flutter, dan Swift **[usulan]**. Project lain diisi sendiri; semua perintah boleh kosong.
- "Coba dulu" memasang kebutuhan dan menjalankan tes di worktree sementara. Kalau tes sudah gagal sebelum ada perubahan, pemilik diberi tahu, karena tanpa itu setiap ticket akan terlihat gagal.
- "File ikut disalin", misalnya `.env`, kosong di awal. Saat menambahkannya, Nail mengingatkan bahwa agent bisa membaca isinya.
- Profil disimpan di SQLite Nail, tidak di project dan tidak ke Supabase.

**Syarat folder.** Folder project harus berupa akar repo git dengan minimal satu commit, dan sedang berada di sebuah branch. Submodule belum didukung. Kalau belum memakai git, tombol "Siapkan git" menampilkan daftar file yang akan masuk commit pertama; tidak ada yang dibuat sebelum disetujui.

**Pekerjaan yang foldernya terlalu luas.** Dua pekerjaan yang tersimpan sekarang memakai seluruh `~/Documents`, sehingga tidak bisa lanjut ke Develop. Selama belum ada ticket yang dimulai, tersedia "Pindahkan ke folder lain" **[usulan]**. Nail menyalin dokumen pekerjaan ke folder baru dan membiarkan yang lama di tempatnya.

## 7. Git

- Saat rencana ticket disetujui, Nail mencatat branch yang sedang terbuka sebagai **branch tujuan** dan membuat `nail/<pekerjaan>` dari commit terakhirnya. Perubahan pemilik yang belum di-commit tidak ikut, dan Nail memberi tahu sebelum mulai.
- Setiap ticket memiliki branch `nail/<pekerjaan>-T01` dan worktree sendiri. Ticket dibuat dari `nail/<pekerjaan>` saat semua yang ditunggunya sudah digabung, jadi hasilnya sudah ikut.
- Worktree berada di `~/Library/Application Support/com.julianreza.nail/worktrees/`.
- Setelah tiap giliran agent, Nail memeriksa perubahan lalu membuat commit. Folder `.claude` baru dan `docs/ai/` tidak ikut. File `.md` atau `.txt` baru yang tidak disebut ticket dipindahkan ke `docs/ai/inbox/`, dengan pengecualian sesuai rancangan awal.
- Semua perintah git milik Nail mematikan hook dan fsmonitor. Hook project bisa berupa file yang baru diubah agent, dan akan berjalan di luar sandbox. Akibatnya, pemeriksaan pre-commit project tidak berjalan; yang penting perlu masuk ke perintah tes.
- Operasi git yang mengubah repo antre satu per satu per project, walaupun ticketnya paralel.
- Worktree dihapus setelah ticketnya digabung. Branch ticket dihapus setelah penggabungan akhir. Ticket yang dibatalkan tetap menyimpan branch-nya.

## 8. Perjalanan satu ticket

```
Antre → Develop → Test → Review → gabung ke branch pekerjaan
          ↑         │       │
          └─ temuan ┴───────┘   paling banyak 3 kali Develop
```

| | Develop | Test | Review |
|---|---|---|---|
| Diterima agent | Ticket, dokumen, `RULES.md`, temuan sebelumnya | Ticket, dokumen, perubahan kode | Ticket, dokumen, perubahan kode, daftar tes yang diubah atau dihapus |
| Boleh mengubah | Semua file di worktree | Hanya file tes | Tidak ada |
| Boleh menjalankan perintah | Ya | Ya | Tidak |
| Hasil agent | Ringkasan | Penilaian tiap kriteria selesai dan temuannya | Temuan beserta file dan barisnya |
| Lulus kalau | Ada perubahan | Perintah tes berhasil **dan** semua kriteria terpenuhi | Tidak ada temuan yang wajib diperbaiki |

- Setiap giliran memakai sesi baru. Review tidak pernah melihat percakapan Develop.
- **Test:** agent menulis tes yang kurang, lalu Nail sendiri menjalankan perintah tes. Perubahan Test di luar file tes dibuang dan dicatat. Kesalahan kode kembali ke Develop. Pola file tes ditebak dan bisa diubah di profil.
- Project tanpa perintah tes dinilai dari kriteria saja dan diberi label "tanpa tes otomatis". Ticket tanpa kriteria, seperti pada "Perubahan kecil", dinilai dari permintaannya.
- **Review** membagi temuan menjadi "wajib diperbaiki" dan "saran". Saran tampil di ticket tetapi tidak mengembalikannya ke Develop **[usulan]**.
- Develop yang selesai tanpa perubahan menjadi "Butuh Anda", kecuali saat memperbaiki temuan: ticket itu dilanjutkan ke Test, dan hitungan tiga kali tetap berlaku.
- Tes dibatasi 15 menit, dan satu giliran agent 60 menit **[usulan]**. Waktu menunggu izin tidak dihitung. Yang melewati batas dihentikan dan menjadi "Butuh Anda".

**Bentrok.** Saat digabung dan bentrok, Nail membawa perubahan branch pekerjaan ke worktree ticket. Develop menyelesaikannya satu kali, Nail memastikan tidak ada tanda bentrok tersisa, lalu Test dan Review diulang. Kalau bentrok lagi: "Butuh Anda".

**Ulangi.** Pemilik bisa mengulang tahap dari titik git di awal tahap itu, termasuk setelah mengganti agent. Hasil yang belum selesai disimpan dulu sebagai cadangan di git, jadi tidak hilang.

## 9. Batas keamanan

**Agent**
- Sandbox wajib aktif. Kalau tidak bisa, ticket tidak dimulai. Agent tidak bisa keluar dari sandbox.
- Boleh menulis: worktree ticketnya, cache milik Nail untuk project itu, dan folder sementara.
- Boleh membaca di home: worktree-nya, folder `.git` project, dan folder alat yang ada di profil, misalnya Flutter. Sisanya di home ditolak, termasuk folder project asli dan `.env`.
- Folder `.git` project hanya bisa dibaca.
- Alat baca dan tulis untuk path di luar worktree ditolak Nail secara otomatis, tanpa bertanya ke pemilik. Permintaan jenis lain yang tidak dikenal juga ditolak dan dicatat.

**Perintah yang dijalankan Nail** (pasang, tes, jalankan app) memakai kode yang ditulis agent, jadi juga berjalan di sandbox dengan batas tulis dan baca yang sama. Tes hanya boleh memakai jaringan Mac ini. Pemasangan dan "Jalankan" boleh memakai internet, karena `sandbox-exec` tidak bisa menyaring nama situs.

**Risiko yang tersisa:** agent bisa mengirim isi worktree ke situs yang diizinkan, dan skrip pemasangan paket bisa mengirimnya ke situs mana pun. Daftar situs yang pendek dan "file ikut disalin" yang kosong adalah penjaganya.

**Izin membuka situs** memakai kartu izin yang sudah ada: Izinkan sekali, Izinkan untuk project ini, atau Tolak. "Izinkan untuk project ini" menambah situsnya ke profil. Nail tidak memakai saran aturan dari Claude, karena saran itu mengubah setelan Claude Code pribadi pemilik.

## 10. Paralel, kuota, dan saat Nail ditutup

- Batasnya memakai setelan agent bersamaan yang ada, 1 sampai 8, awalnya 3. Perintah tes dari Nail ikut memakai jatah ticketnya.
- Ticket yang menunggu izin melepas jatahnya supaya ticket lain bisa mulai. Setelah dijawab, ticket itu menunggu jatah lagi sebelum lanjut.
- "Tes satu per satu" membuat perintah tes dan pemasangan antre, untuk project dengan database bersama. Selain itu, setiap ticket mendapat `PORT` berbeda.
- **Kuota habis:** ticket yang terkena menjadi "Menunggu kuota", dan ticket Claude lain di pekerjaan itu tidak dimulai. Pemilik melanjutkannya dengan satu tombol atau lewat Jadwal.
- **Nail ditutup atau mati:** proses dihentikan. Saat dibuka lagi, ticket yang sedang berjalan menjadi "Butuh Anda: terhenti". Hasil di worktree masih ada, dan pemilik memilih Lanjutkan (agent baru meneruskan dari file yang ada) atau Ulangi. Penggabungan dan tes gabungan yang terputus diperiksa dari keadaan git sebelum diulang.
- Catatan proses disimpan, supaya proses yang tertinggal setelah Nail mati bisa ditemukan dan dihentikan saat dibuka lagi. Nail mencocokkan waktu mulainya, jadi proses lain yang kebetulan bernomor sama tidak ikut dimatikan.

## 11. Coba dan Gabung

- Setelah semua ticket digabung, Nail menjalankan tes sekali lagi di branch pekerjaan.
- "Jalankan" menyalakan app dari worktree itu dan menampilkan alamat serta log-nya. Tombolnya menjadi "Hentikan". App berhenti saat pemilik menekan Puas atau menutup Nail.
- Catatan pemilik menjadi ticket baru, seperti sekarang.
- **Gabung** hanya memajukan branch tujuan, sehingga folder project tidak pernah berisi bentrok:
  1. Folder project harus berada di branch tujuan, tanpa perubahan yang belum di-commit di luar `docs/ai/`. Kalau tidak, Nail menjelaskan penghalangnya dan tidak mengubah apa pun.
  2. Kalau branch tujuan sudah maju, perubahannya digabung dulu ke branch pekerjaan dan tes gabungan diulang. Kalau bentrok, Nail menawarkan ticket baru untuk menyelesaikannya.
  3. Pekerjaan baru disebut "Selesai" setelah penggabungan berhasil.

## 12. Tampilan

Layar yang ada dipakai terus: kru berdampingan, detail ticket, kartu izin, kotak Butuh Anda, dan Coba. Yang baru:

- Kartu "Siapkan project" (bagian 6).
- Di detail ticket: tab Perubahan (daftar file dan diff untuk dibaca), hasil tes beserta keluarannya, dan temuan Review.
- Di rencana ticket: tombol "Setujui dan mulai", dengan jumlah ticket, jumlah agent bersamaan, dan pemberitahuan bahwa kuota langganan akan dipakai.
- Di Gabung: jumlah ticket, jumlah file, branch tujuan, dan penghalangnya kalau ada.

Gambar pilihan kartu "Siapkan project" dan tab Perubahan ditunjukkan ke pemilik sebelum dibangun.

## 13. Perubahan di kode

- **Git, sandbox, dan perintah project** menjadi tiga bagian baru di `NailCore`, masing-masing bisa dites sendiri. `JobOperations` memakainya untuk menggantikan `FakeOperations` di project nyata.
- **`ClaudeAdapter`** menerima folder kerja per permintaan, karena sekarang satu folder untuk seluruh project. Proses Claude tetap menerima masukan selama berjalan, supaya jawaban izin bisa dikirim.
- **`Job`**
  - Penghalang untuk project nyata dihapus, dan `folderIssue` hanya menolak alur yang masih belum didukung.
  - Sekarang pekerjaan langsung berstatus `merged` sebelum git selesai, dan hasil gabung ticket hanya "berhasil" atau "bentrok". Keduanya perlu mengenal kegagalan lain, misalnya disk penuh.
  - "Ulangi" pada ticket yang sudah lulus tetapi belum digabung sekarang kembali ke Develop. Seharusnya hanya mengulang penggabungan.
- **`JobRunner`** sekarang hanya memulihkan tahap biasa saat dibuka lagi. Ticket, penggabungan, dan tes gabungan perlu ikut dipulihkan.
- **Skill** `develop`, `test`, `review`, dan `catat` belum ada isinya dan ditulis khusus untuk Nail.
- **SQLite** mendapat migrasi baru untuk profil project dan titik git ticket. Data asli dicadangkan sebelum migrasi pertama.
- **Supabase:** kode, diff, perintah, keluaran tes, dan path tidak diunggah. Status ticket tetap terkirim seperti sekarang.

## 14. Pengujian

- **Git** dengan repo sementara: dua ticket paralel, ketergantungan, bentrok, branch tujuan yang maju, folder kotor, hook jahat yang tidak boleh berjalan, dan mati di setiap langkah penggabungan.
- **Sandbox:** tabel di bagian 5 menjadi tes otomatis untuk perintah Nail. Untuk Claude, menjadi uji manual kecil setiap versinya berganti.
- **Protokol izin** dengan rekaman keluaran dari percobaan ini.
- **Alur** dengan `FakeAdapter`: tiga kali gagal, kuota habis saat paralel, izin yang melepas jatah, dan pemulihan setelah mati.
- **Uji akhir** dengan Claude asli di project kecil buatan: "Fitur baru" dengan minimal dua ticket paralel sampai tergabung, dan satu "Perubahan kecil".

Tes tidak memakai data asli atau akun Supabase pemilik.

## 15. Urutan membangun

Fitur baru dibuka untuk pemilik setelah semuanya selesai. Urutan ini hanya untuk pembuat:

1. Membuktikan tiga hal di bagian 5.
2. Git, sandbox, dan profil project.
3. Satu ticket melewati Develop, Test, dan Review.
4. Paralel, bentrok, izin, kuota, dan pemulihan.
5. Coba, Gabung, layar baru, lalu uji akhir.

## 16. Keputusan pemilik

1. **Izin:** disetujui. Perintah di dalam sandbox berjalan tanpa bertanya; izin hanya untuk situs baru.
2. **Commit oleh Nail**, dan hook project tidak dijalankan: disetujui.
3. **Pekerjaan POS, belum diputuskan:** nama folder barunya, dan Flutter atau web. Ini tidak menghalangi pembangunan, hanya pemakaian untuk POS. Untuk Flutter, Flutter dan Android SDK harus dipasang dulu.

## 17. Diserahkan ke pembuat

Bentuk tabel dan nama tipe, cara menampilkan diff, isi rinci skill, pola tebakan file tes, dan susunan profil `sandbox-exec`.
