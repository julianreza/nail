# Nail: satu pintu untuk semua coding agent

Status: disetujui pemilik pada 2026-12-23
Nama "Nail" diambil dari nama repo dan hanya nama kerja.

Tanda **[usulan]** berarti keputusan perancang yang ikut disetujui bersama dokumen ini, tetapi tidak dibahas satu per satu dengan pemilik. Yang tanpa tanda berasal dari pemilik, dibahas langsung dengannya, atau merupakan akibat langsung dari permintaannya.

## 1. Maksud

Pemilik membuat software dengan urutan: brainstorming, grill me, spec, ticket, develop, testing, review. Ia sering berganti agent (Claude Code, Codex, Hermes). Akibatnya:

- dokumen buatan AI tercecer di sembarang tempat;
- ia lupa memakai skill, dan lupa skill mana yang cocok;
- setiap ganti agent, cara kerjanya berantakan lagi.

Nail adalah app Mac yang menjadi satu pintu. Alur kerja, skill, dan dokumen tinggal di Nail dan di project, bukan di agent tertentu. Agent boleh berganti; cara kerjanya tetap.

UI yang keren adalah alasan utama membuat app sendiri. Kualitas tampilan adalah syarat, bukan polesan terakhir.

## 2. Tujuan, bukan tujuan, dan yang harus dihindari

**Tujuan**
1. Menjalankan pekerjaan dari ide sampai kode yang sudah direview di satu app.
2. Setiap tahap membawa skill yang tepat tanpa pemilik harus mengingatnya.
3. Setiap tahap bisa memakai agent berbeda.
4. Semua dokumen AI berada di satu tempat dengan nama yang konsisten.
5. Beberapa ticket dikerjakan paralel tanpa saling menimpa.
6. Tahapnya dinamis: susunan alur mengikuti peruntukan pekerjaannya, dan pemilik bisa menyusunnya sendiri.

**Bukan tujuan versi pertama**
- Memindahkan pekerjaan setengah jadi dari satu agent ke agent lain. Pergantian terjadi antartahap.
- Dipakai atau dijual ke orang lain, App Store, sinkronisasi cloud, versi iPhone.
- Menjadi editor kode. File dibuka di editor pilihan pemilik.
- Memanggil API model langsung. Nail menjalankan CLI agent yang sudah terpasang.

**Kegagalan walaupun secara teknis jalan**
- Tampilannya biasa saja, atau terasa seperti kumpulan terminal.
- Pemilik masih harus mengingat nama skill atau mencari dokumen.
- Dokumen AI masih muncul di luar folder yang ditentukan.
- Pemilik kembali membuka terminal untuk pekerjaan harian.

## 3. Batasan

- **App native Mac dengan Swift/SwiftUI**, dipilih pemilik. Target macOS 26 ke atas; Mac pemilik sudah memakai versi itu.
- **Versi pertama memakai Claude dengan langganan (Pro/Max)**, bukan API key. Codex lalu Hermes menyusul.
- Nail menjalankan binary `claude` resmi yang tidak diubah dan sudah login. Nail tidak membaca, menyimpan, atau meneruskan kredensial. Login dilakukan lewat alur resmi masing-masing CLI.
- Aturan Anthropic melarang developer pihak ketiga menawarkan login Claude.ai di app mereka. Karena itu desain ini hanya untuk pemakaian pribadi. Kalau kelak dibagikan, bagian ini harus ditinjau ulang.
- Jangan memakai `claude --bare`, karena mode itu tidak memakai login langganan.
- App di luar App Sandbox, karena harus menjalankan CLI, git, dan membaca folder project.
- UI hanya bisa di-build dan dijalankan di macOS. Karena itu logika dipisah dari UI (bagian 9).

## 4. Pendekatan yang dipertimbangkan

| Pendekatan | Kelebihan | Kekurangan |
|---|---|---|
| Electron | UI bebas, bisa diuji di lingkungan cloud | Lebih besar dan boros memori |
| **Native Swift (dipilih)** | Paling ringan, paling terasa seperti app Mac | UI harus dicoba di Mac; iterasi lebih lambat |
| Mengubah app open source yang ada | Menjalankan agent paralel sudah tersedia | Tampilan dan alur mengikuti rancangan orang lain |

Perancang menyarankan Electron. Pemilik memilih Swift.

## 5. Alur kerja

Pemilik meminta tahap yang dinamis sesuai peruntukan. Karena itu **alur** adalah daftar tahap yang bisa disusun, dan project bisa memakai beberapa alur.

**Alur bawaan** (semuanya bisa disunting, digandakan, atau dihapus) **[usulan]**

| Peruntukan | Tahap |
|---|---|
| Fitur baru | Brainstorm → Grill me → Spec → Desain UI (kalau ada tampilan) → Ticket → Develop → Test → Review → Coba → Catat |
| Perbaiki bug | Cari penyebab → Develop → Test → Review → Coba → Catat |
| Perubahan kecil | Develop → Test → Review |
| Matangkan ide | Brainstorm → Grill me → Spec, tanpa kode |

**Memulai pekerjaan.** Pemilik menulis apa yang ingin dikerjakan. Nail menyarankan alur yang cocok beserta alasannya, dan pemilik menerima, memilih alur lain, atau mengubah tahapnya. Alur tidak pernah dipilih diam-diam **[usulan]**.

**Jenis tahap.** Setiap tahap adalah salah satu dari enam jenis. Jenis menentukan perilaku dan izinnya, sedangkan nama, skill, agent, model, dan dokumen masukannya bebas diatur **[usulan]**.

| Jenis | Perilaku | Contoh |
|---|---|---|
| Percakapan | Tanya jawab dengan pemilik, menghasilkan dokumen | Brainstorm, Grill me |
| Dokumen | Agent menulis satu dokumen; bisa minta persetujuan | Spec, Cari penyebab, Desain UI, Catat |
| Pecah ticket | Menghasilkan daftar ticket dan ketergantungannya | Ticket |
| Kerja | Mengubah kode, per ticket | Develop |
| Cek | Lulus atau gagal, per ticket; gagal kembali ke Kerja terdekat sebelumnya | Test, Review, Cek keamanan |
| Coba | Tanpa agent: pemilik menjalankan hasil gabungan dan menilainya | Coba |

**Aturan susunan**
- Percakapan berada sebelum tahap per ticket. Dokumen berada sebelum tahap per ticket atau setelah Coba.
- Coba paling banyak satu, setelah semua tahap per ticket. Kalau alur yang mengubah kode tidak memiliki Coba, pemilik langsung diminta menggabung setelah tes gabungan.
- Cek keamanan, performa, dan deploy sengaja tidak ada di alur bawaan, karena setiap tahap memakai kuota dan waktu. Pemilik menyisipkannya saat perlu.
- Pecah ticket paling banyak satu, tepat sebelum Kerja pertama. Tanpa Pecah ticket, seluruh pekerjaan menjadi satu ticket.
- Cek harus memiliki Kerja di depannya. Penyusun alur mencegah susunan yang tidak sah dan menjelaskan alasannya.
- Pekerjaan yang sedang jalan memakai salinan alurnya sendiri. Menyunting alur tidak mengubah pekerjaan itu, tetapi tahap yang belum dimulai di dalamnya boleh ditambah, dilewati, atau dipindah.

**Contoh: alur Fitur baru**

```
Brainstorm → Grill me → Spec → [Desain UI] → Ticket ─┬→ Develop → Test → Review ─┐
 percakapan  percakapan  ✋         ✋         ✋     ├→ Develop → Test → Review ─┼→ Coba → Catat → Gabung
                                                     └→ Develop → Test → Review ─┘   ✋      ✋       ✋
✋ = menunggu persetujuan pemilik
```

Satu putaran alur disebut **pekerjaan**. Satu project dapat memiliki banyak pekerjaan.

| Tahap | Bentuk | Hasil | Selesai ketika |
|---|---|---|---|
| Brainstorm | Percakapan | `01-brainstorm.md` | Pemilik menekan Lanjut |
| Grill me | Percakapan; agent menguji ide dengan satu pertanyaan tajam setiap kali | `02-grill.md`: keputusan, risiko, yang belum terjawab | Pemilik menekan Lanjut |
| Spec | Agent menulis, pemilik mengomentari | `03-spec.md` | Pemilik menyetujui |
| Desain UI | Agent membuat layar HTML yang bisa dilihat, beserta catatan susunan, status, dan komponennya. Pemilik mengomentari elemennya dan meminta revisi | `04-desain-ui.md` | Pemilik menyetujui; dilewati kalau pekerjaannya tidak memiliki tampilan |
| Ticket | Agent memecah spec. Pemilik mengomentari ticketnya dan meminta revisi | `tickets/T01-*.md` dan seterusnya, dengan ketergantungan | Setiap poin spec memiliki ticket dan pemilik menyetujui daftar |
| Develop | Otomatis, per ticket | Commit di branch ticket | Agent selesai dan ada perubahan |
| Test | Otomatis, per ticket | `test/T01.md`, lulus atau gagal; tes baru di-commit ke branch ticket | Lulus |
| Review | Otomatis, per ticket | `review/T01.md`, lulus atau perlu perbaikan | Lulus |
| Coba | Pemilik menjalankan hasil gabungan | Catatan pemilik, menjadi ticket baru kalau ada | Pemilik menekan Puas |
| Catat | Agent merangkum keputusan dan aturan baru | `05-catatan.md` dan usulan perubahan `RULES.md` | Pemilik menyetujui atau membuang usulan |

**Arti Test.** Agent menulis tes untuk kriteria selesai yang belum tercakup, lalu Nail sendiri menjalankan perintah tes project. Lulus berarti perintah itu berhasil dan setiap kriteria dinilai terpenuhi. Agent Test tidak boleh memperbaiki kode produk; kesalahan dikembalikan ke Develop. Project tanpa perintah tes dinilai dari kriteria saja, dan laporannya diberi label "tanpa tes otomatis". Otomasi browser atau UI tidak termasuk versi pertama **[usulan]**.

**Kelengkapan Ticket.** Poin spec diberi nomor (S1, S2, ...) dan setiap ticket menyebut poin yang dicakupnya. Nail mencocokkannya dan menandai poin tanpa ticket sebelum pemilik menyetujui daftar.

**Review independen.** Review selalu memakai sesi baru yang hanya menerima ticket, dokumen, dan perubahan kode, bukan obrolan Develop. Kalau lebih dari satu agent tersedia, Nail menyarankan agent Review yang berbeda dari agent Develop.

**Coba.** Setelah semua ticket digabung ke branch pekerjaan, Nail menjalankan tes project sekali lagi pada gabungannya. Pemilik menekan "Jalankan" untuk mencoba hasilnya dengan perintah jalan milik project. Kalau belum puas, catatannya menjadi ticket baru di pekerjaan yang sama, lalu kembali ke Coba setelah ticket itu selesai.

**Catat.** Agent menerima semua dokumen pekerjaan dan mengusulkan keputusan serta aturan yang berguna untuk pekerjaan berikutnya. `RULES.md` hanya berubah setelah pemilik menyetujui, dan usulan harus singkat supaya file itu tidak membengkak. Setelah itu barulah tombol Gabung ke branch utama tersedia. Catat boleh dilewati.

**Aturan perpindahan**
- Tahap berikutnya menerima isi dokumen tahap sebelumnya, bukan riwayat obrolan. Inilah yang membuat agent bisa diganti antartahap.
- Tahap yang sudah selesai bisa dibuka lagi. Kalau dokumennya berubah, tahap sesudahnya ditandai "perlu ditinjau"; tidak ada yang dihapus atau dijalankan ulang otomatis.
- Tahap Cek yang gagal mengembalikan ticket ke tahap Kerja bersama temuannya. Setelah 3 percobaan Kerja, ticket menjadi "Butuh Anda" **[usulan]**.

**Mengatur alur.** Alur disimpan sebagai data, berlaku untuk semua project, dan bisa ditimpa per project. Layar penyusun alur termasuk versi pertama: tambah, hapus, geser tahap, lalu atur jenis, skill, agent, dan model tiap tahap.

## 6. Dokumen

```
<project>/docs/ai/
  RULES.md                      aturan project untuk semua agent
  <nama-pekerjaan>/
    01-brainstorm.md
    02-grill.md
    03-spec.md
    04-desain-ui.md
    05-catatan.md
    tickets/T01-login.md
    test/T01.md
    review/T01.md
  inbox/                        dokumen nyasar yang dipindahkan Nail
```

Contoh di atas untuk alur Fitur baru. Polanya: tahap Percakapan dan Dokumen menjadi `NN-<tahap>.md` sesuai urutannya, dan tahap Cek menjadi `<tahap>/T01.md`. Nomor tidak berubah setelah dokumennya dibuat.

Lokasi `docs/ai/` adalah **[usulan]** dan bisa diganti per project.

- **Nail yang menulis dokumen, bukan agent.** Pada semua tahap kecuali Kerja dan Test, agent hanya boleh membaca. Agent mengembalikan isi dokumen, lalu Nail menyimpannya. Dengan begitu dokumen tidak mungkin nyasar pada tahap itu. Laporan Test juga ditulis oleh Nail dari hasil agent.
- **Setelah tahap Kerja dan Test**, Nail memeriksa file `.md` dan `.txt` baru. Yang tidak disebut di ticket dipindahkan ke `inbox/` dan ditampilkan di UI. Pengecualian: `README`, `CHANGELOG`, `LICENSE`, `AGENTS.md`, `CLAUDE.md`, dan file yang sudah ada sebelumnya. Nail tidak pernah menghapus.
- **Dokumen lama yang sudah tercecer**: saat project ditambahkan, Nail menampilkan daftar file `.md` di luar `docs/` dan pemilik memilih mana yang dipindahkan. Tidak ada pemindahan tanpa persetujuan **[usulan]**.
- **Aturan bersama**: isi `RULES.md` disertakan di setiap tahap untuk semua agent. Nail menawarkan menambah satu blok bertanda di `AGENTS.md` dan `CLAUDE.md` yang menunjuk ke `RULES.md`, supaya aturan juga berlaku saat agent dipakai di luar Nail.
- Ticket memakai front matter: `id`, `title`, `status`, `depends_on`, `covers` (poin spec). Badan ticket berisi tujuan, kriteria selesai, dan file yang mungkin terkait.

## 7. Skill

- Nail membawa satu skill bawaan untuk setiap tahap di alur bawaan, berupa folder dengan `SKILL.md` format terbuka. Skill bawaan ditulis khusus untuk Nail.
- Nail menyertakan isi skill ke instruksi tahap. Skill tidak perlu dipasang di masing-masing agent, jadi perilakunya sama ketika agent diganti. File pendukung diberikan lewat path yang boleh dibaca agent.
- Saat pemilik menambah tahap, Nail menawarkan daftar skill yang tersedia dengan penjelasan singkat, supaya ia tidak perlu mengingat namanya. Tahap tidak bisa disimpan tanpa skill atau instruksi.
- UI selalu menunjukkan skill yang aktif di tahap itu. Pemilik bisa menyunting salinannya, atau mengganti dengan skill dari folder mana pun, termasuk yang sudah terpasang di `~/.claude/skills`.
- Plugin, hook, server MCP, dan aturan izin yang dipasang pemilik di Claude Code **tidak** ikut berlaku di dalam Nail. Kalau ikut, aturan izin lama bisa melewati persetujuan Nail dan skill lain bisa bersaing dengan skill tahap. Pemakaian Claude Code di luar Nail tidak berubah **[usulan]**.

## 8. Paralel, git, dan izin

**Git**
- Tiap pekerjaan yang mengubah kode memiliki branch `nail/<pekerjaan>` dan tiap ticket memiliki branch `nail/<pekerjaan>-T01`. Semuanya dikerjakan di worktree di `~/Library/Application Support/com.julianreza.nail/worktrees/`, sehingga pekerjaan pemilik di folder project tidak terganggu.
- Di folder project, Nail hanya menulis ke `docs/ai/` tanpa diminta. Hal lain (memindahkan dokumen lama, blok di `AGENTS.md`/`CLAUDE.md`, `git init`, penggabungan akhir) hanya terjadi setelah pemilik menekan tombolnya.
- Dokumen langsung ditulis ke `docs/ai/` di folder project, jadi seketika terlihat di Finder, editor, dan agent lain. Dokumen tidak pernah masuk ke branch pekerjaan, supaya penggabungan tidak bentrok. Pemilik meng-commit dokumen dengan satu tombol yang hanya menyertakan `docs/ai/` **[usulan]**.
- Ticket yang lulus semua tahap Cek digabung otomatis ke branch pekerjaan, supaya ticket yang bergantung padanya bisa mulai. Penggabungan ke branch utama selalu menunggu pemilik **[usulan]**.
- Kalau ada konflik, agent tahap Kerja diminta menyelesaikannya satu kali di branch ticket, lalu semua tahap Cek diulang. Kalau masih gagal: "Butuh Anda".
- Penggabungan akhir hanya berjalan kalau folder project berada di branch tujuan dan tidak ada perubahan yang belum di-commit di luar `docs/ai/`. Kalau tidak, Nail menjelaskan apa yang menghalangi dan tidak mengubah apa pun.
- Nail tidak melakukan push. Project tanpa git ditawari `git init` saat ditambahkan.

**Profil project.** Worktree baru tidak memiliki dependency, `.env`, atau hasil build. Karena itu setiap project memiliki profil yang ditebak Nail dan dikonfirmasi pemilik sekali **[usulan]**:
- perintah persiapan (misalnya `npm install`), perintah tes, dan perintah menjalankan app;
- file di luar git yang boleh disalin ke worktree, seperti `.env`. Default kosong, karena agent bisa membacanya;
- port berbeda untuk tiap ticket lewat variabel `PORT`;
- pilihan "Test satu per satu" untuk project dengan database atau sumber daya bersama.

**Penjadwalan**
- Ticket mulai kalau semua `depends_on` sudah digabung dan slot tersedia. Batas default 3 agent bersamaan, bisa diubah 1 sampai 8 **[usulan]**.
- Agent yang terkena batas kuota membuat ticket berstatus "Menunggu kuota". Pemilik bisa menjalankannya lagi nanti, atau mengganti agent dan mengulang **tahap itu dari awal**, dari titik git di awal tahap.

**Izin**
- Izin mengikuti jenis tahap. Percakapan, Dokumen, dan Pecah ticket: hanya membaca, ditambah pencarian web. Cek: hanya membaca, kecuali diberi izin "boleh menulis tes dan menjalankan perintah" seperti pada Test.
- Cari penyebab perlu mereproduksi bug, jadi boleh menjalankan perintah dari daftar izin di worktree sementara yang dibuang setelah tahap selesai.
- Kerja, dan Cek dengan izin tadi: boleh mengubah file di worktree ticket dan menjalankan perintah yang ada di daftar izin project. Daftar awal ditebak dari project (misalnya `npm test`) dan dikonfirmasi pemilik.
- Perintah lain memunculkan permintaan izin di UI: Izinkan sekali, Izinkan untuk project ini, atau Tolak. Ticket menunggu; ticket lain tetap berjalan.
- Nail tidak pernah memakai mode yang melewati semua izin.

**Status ticket:** Antre, Berjalan (dengan nama tahapnya), Menunggu kuota, Butuh Anda, Digabung, Dibatalkan.

**Kalau app ditutup atau mati**, proses agent dihentikan. Saat dibuka lagi, tahap yang terputus ditandai dan bisa dilanjutkan (sesi yang sama) atau diulang. Tidak ada yang jalan ulang tanpa diminta.

## 9. Susunan app

```
NailApp  (SwiftUI, hanya macOS)      layar, animasi, notifikasi
   │
NailCore (Swift package tanpa UI)    mesin alur, dokumen, skill, git, penjadwal
   │
AgentAdapter (protocol)
   ├─ ClaudeAdapter   versi pertama
   ├─ CodexAdapter    menyusul
   ├─ HermesAdapter   menyusul
   └─ FakeAdapter     untuk tes dan mode demo
```

- `NailCore` tidak mengimpor framework UI Apple, supaya tesnya bisa jalan di Linux (image Docker `swift` resmi) dan macOS.
- **AgentAdapter** menyediakan: cek terpasang/versi/login, mulai, lanjutkan sesi, hentikan. Semua keluaran diterjemahkan menjadi kejadian yang sama: teks, pemakaian alat, permintaan izin, selesai (dengan hasil), gagal (belum terpasang, belum login, kuota habis, lainnya). UI dan mesin alur hanya mengenal kejadian ini.
- **ClaudeAdapter** menjalankan `claude -p` dengan masukan dan keluaran `stream-json`, `--session-id` buatan Nail, `--resume` untuk melanjutkan, `--append-system-prompt-file` untuk skill dan aturan, `--tools` untuk membatasi alat per tahap, `--allowedTools` untuk izin, `--setting-sources` dan `--strict-mcp-config` untuk memisahkan dari pengaturan pribadi (bahwa login langganan tetap terbaca harus dibuktikan paling awal), dan `--permission-prompt-tool` untuk meneruskan permintaan izin ke UI.
- **CodexAdapter**: hasil pencarian menunjukkan `codex exec --json`, `codex exec resume <id>`, `--output-schema`, dan sandbox read-only sebagai default. **HermesAdapter**: ada mode `-q`, `--resume`, dan `hermes acp`, dengan perilaku berbeda antarversi. Keduanya belum dibaca dari dokumentasi resmi dan wajib diverifikasi di Mac sebelum adapternya dirancang rinci.
- App Mac tidak mewarisi PATH dari terminal. Lokasi CLI dicari lewat login shell dan bisa diatur manual.
- Dokumen di `docs/ai/` adalah sumber kebenaran untuk isi. Status proses, id sesi, dan log disimpan di `~/Library/Application Support/com.julianreza.nail/`.

## 10. Tampilan

**Desain disetujui pemilik pada 23 Desember 2026.** Salinannya ada di `docs/design/`. Kalau teks di bagian ini berbeda dengan desain itu, desain yang berlaku.

**Gaya: timbul-cekung (neumorphism).** Semua permukaan memakai satu material, dan kedalaman hanya datang dari bayangan dengan cahaya dari kiri atas.
- **Timbul** berarti bisa ditekan atau berdiri sendiri: tombol, kartu. **Cekung** berarti wadah, isian, atau pilihan yang aktif. Tombol yang ditekan berubah dari timbul menjadi cekung.
- **Coral** hanya untuk yang aktif, yang butuh pemilik, dan satu tindakan utama.
- Mode terang dan gelap mengikuti macOS.
- Jendela tidak memakai Liquid Glass; sidebar dan toolbar memakai material yang sama dengan isi.
- Status selalu punya teks atau ikon, tidak hanya bayangan. Kontras teks minimal 4.5:1. Fokus keyboard memakai garis coral 2 pt.
- Agent dibedakan dengan simbol dan nama, bukan warna.
- Kode dan isi dokumen berada di permukaan datar supaya mudah dibaca.

| Token | Terang | Gelap |
|---|---|---|
| dasar | `#EBE9E5` | `#2A2A2D` |
| cahaya, bayangan | `#FFFFFF` `#CDC8C1` | `#414147` `#141416` |
| kenop timbul | `#F1EFEC` | `#303034` |
| teks, teks kedua | `#2B2A2D` `#635F5B` | `#ECEAE6` `#ABA8A3` |
| coral, teks coral | `#EE7350` `#A93C19` | `#EE7350` `#F79A7E` |
| lulus | `#2F6B4F` | `#8FCBAE` |
| permukaan baca | `#F8F7F5` | `#1F1F22` |

Teks di atas coral selalu `#2B2A2D`. Radius: kartu 28, panel 26, tombol dan isian berbentuk pil.

**Sidebar dua kolom dan Setting** (disetujui pemilik 25 Desember 2026): sidebar sekarang berupa strip ikon timbul dengan logo Nail di puncaknya, ditambah kolom pekerjaan di sebelahnya. Layar Setting sudah ada. Rinciannya di [rancangan sidebar dua kolom](2026-12-25-sidebar-dua-kolom-setting-design.md).

**Komponen: susunan dan perilaku dari [affectUI](https://www.affectui.com/components)**, ditulis ulang di SwiftUI dalam gaya di atas.
- Sumbernya kode resmi di GitHub (`flohoeller/affectui`, lisensi MIT). Pemberitahuan lisensinya disertakan di app dan repo.
- Semua 51 komponen gratis dan 4 efek gerak dibuat ulang dan terlihat di halaman Galeri.
- Komponen Pro boleh ditiru sebagai referensi susunan dan perilaku (keputusan pemilik, 24 Desember 2026). Komponennya sendiri tidak diambil: kode sumber Pro tidak dipakai, dan versi Nail ditulis sendiri di SwiftUI dengan gaya di atas.
- **Kanvas Desain UI** (diminta pemilik 25 Desember 2026): layar desain tampil hidup dengan lebar ponsel atau desktop.
  - Mode Komentar menandai elemen yang diklik dengan pin bernomor. Komentar disimpan dulu; "Minta revisi" mengirim semuanya sekaligus dan menjalankan ulang tahapnya. Komentar baru dianggap selesai setelah desain barunya datang.
  - Desain lama tetap terlihat selama direvisi dan kalau revisinya gagal. Setelah tahapnya disetujui, kanvas hanya untuk dibaca. Tahap tanpa layar kembali ke tampilan dokumen.
  - HTML desain dianggap isi asing: skripnya tidak dijalankan, jaringan dan pindah halaman diblokir, dan tidak ada data yang disimpan. Desain harus berdiri sendiri; font, gambar, dan CSS dari luar perlu disalin ke lokal lebih dulu.
  - **Google Stitch** bisa mengerjakan tahap ini (disambungkan 25 Desember 2026). Sakelarnya di Setting, mati di awal, dan berlaku untuk pekerjaan baru; pekerjaan contoh tetap memakai desain contoh. Stitch hanya bisa dipilih untuk Desain UI.
    - Nail memanggil server MCP Stitch langsung lewat HTTPS, tanpa CLI agent. Kuncinya di Keychain (`nail-stitch`). Ini pengecualian dari aturan "tidak menyimpan kredensial" di bagian CLI, karena Stitch tidak memiliki CLI yang login sendiri.
    - "Minta revisi" memakai `edit_screens`, satu permintaan per layar yang dikomentari. Stitch membuat layar dengan id baru; layar lama digantikan dan namanya dipertahankan. Tahap yang diulang setelah revisi gagal melanjutkan revisinya.
    - Permintaan tidak diulang otomatis, karena setiap permintaan memakai kuota.
    - Selama agent lain masih contoh, hanya teks permintaan yang dikirim, bukan dokumen contohnya.
- **Papan ide Brainstorm** (dipilih pemilik 26 Desember 2026): pertanyaan agent tampil satu per satu dengan saran agent dan "Terserah agent", lalu semua jawaban dikirim sekaligus. Di bawahnya, draf tampil sebagai papan: masalah dan pemakai, keputusan pemilik, asumsi agent, yang masih terbuka, dan yang tidak termasuk. Asumsi bisa dikoreksi langsung; jawaban yang sudah dipilih ikut terkirim. Percakapan dilipat di bawah. Grill me memakai pertanyaan dan lipatan yang sama, dengan draf sebagai dokumen. Draf tanpa bagian yang dikenali juga tampil sebagai dokumen.
- **Layar Spec** (dipilih pemilik 25 Desember 2026): dokumen dengan poin bernomor tampil sebagai daftar poin, dengan tujuan di atas dan "Tidak termasuk" di bawahnya. Memilih poin menampilkan kriteria selesainya dan ticket yang mengerjakannya; poin tanpa ticket ditandai.
  - Agent menulis `## Tujuan`, `## Poin` (baris `S1 Judul`, lalu kriterianya sebagai butir), dan `## Tidak termasuk`. Bagian lain tetap ditampilkan. Dokumen tanpa poin bernomor, atau dengan nomor ganda, memakai tampilan dokumen biasa.
  - Selama menunggu persetujuan, tiap poin dan seluruh dokumen bisa dikomentari, lalu "Minta revisi" mengirim semuanya sekaligus. Dokumen tanpa poin hanya bisa dikomentari secara keseluruhan. Kalau revisinya gagal, dokumen lama dan komentarnya tetap ada.
- **Peta ticket** (dipilih pemilik 25 Desember 2026): rencana ticket tampil sebagai kartu yang disusun menurut urutan kerja. Ticket di langkah yang sama bisa mulai bersamaan, dan garis menghubungkan ticket dengan yang ditunggunya.
  - Kartu yang dipilih menampilkan tujuan, kriteria selesai, dan bunyi poin spec yang dicakupnya. Masalah rencana tampil di atas peta.
  - Selama menunggu persetujuan, tiap ticket bisa dikomentari. "Minta revisi" mengirim semuanya sekaligus beserta rencana sekarang. Komentar baru dianggap selesai setelah rencana barunya datang; kalau revisinya gagal, rencana lama dan komentarnya tetap ada.
  - Setelah disetujui, peta hanya untuk dibaca dan setiap kartu menunjukkan status terkininya.
- Rel alur, penyusun alur, kartu izin, kartu ticket, linimasa agent, pencarian cepat, dan tampilan perubahan kode adalah rancangan Nail sendiri.

- Alur di bagian atas adalah ciri khas app: tahap aktif menyala, dan pekerjaan terlihat mengalir ke tahap berikutnya. Gerakan hanya dipakai saat ada perubahan nyata, dan menghormati Reduce Motion.
- **Rel alur berpola estafet** (disetujui pemilik 24 Desember 2026, menggantikan rel cekung di `docs/design/`). Polanya mengacu pada Handoff Relay dari affectUI.
  - Setiap tahap adalah ubin datar berisi ikon tahapnya, dengan nama tahap dan nama agent di bawahnya. Tahap Coba bertuliskan "Anda" karena tidak memakai agent.
  - Ubin tahap yang sudah selesai bisa ditekan (diminta pemilik 25 Desember 2026), jadi ubinnya timbul, dan cekung selama layarnya terbuka. Ubin lain tetap datar. Yang terbuka adalah layar penuh tahap itu, hanya untuk dibaca: percakapan beserta dokumennya, dokumen, rencana ticket, aktivitas tiap ticket, atau hasil tes gabungan. Tahap yang dilewati tidak bisa dibuka karena tidak punya hasil. "Kembali ke pekerjaan", Esc, atau menekan ubin tahap aktif menutupnya.
  - Ubin tersambung garis yang terisi setelah tahapnya lewat. Ubin tahap aktif berwarna coral, dan ubin yang belum mulai bergaris putus-putus.
  - Tanda kecil di sudut ubin menunjukkan selesai, dilewati, perlu ditinjau, menunggu kuota, atau gagal.
  - Ticket tampil di bawah tahapnya dan bergeser saat pindah tahap.
  - Pilihan lain yang dipertimbangkan: garis tipis, bilah segmen, kelompok fase, dan Progress Tracker mendatar. Estafet dipilih karena ikon tahap tetap terlihat setelah selesai dan nama agentnya terbaca.
- Keluaran agent ditampilkan sebagai ringkasan yang enak dibaca ("Mengubah 3 file", "Menjalankan tes"). Log mentah ada di balik satu klik.
- "Butuh Anda" adalah hal paling menonjol di layar, disertai notifikasi macOS dan jumlah di menu bar.

**Layar pekerjaan**
```
┌ Project ─┬ Brainstorm ✓ → Grill ✓ → Spec ✓ → Ticket ✓ → Dev ● ─┐
│ nail     ├──────────────────────────────┬──────────────────────┤
│ toko     │ T1 Login    Claude    dev ●  │ Dokumen              │
│          │ T2 Bayar    Claude    test ● │  spec.md             │
│ Butuh    │ T3 Laporan  Claude    antre  │  tickets/ review/    │
│ Anda (1) │                              │  inbox (0)           │
└──────────┴──────────────────────────────┴──────────────────────┘
```

**Layar tahap percakapan**
```
┌ Project ─┬ Brainstorm ● → Grill me → Spec → Ticket → Dev ──────┐
│ nail     ├ Agent: Claude ▾ ──────────────────────── [Lanjut →] ─┤
│          │ Pertanyaan 1 dari 3                                 │
│          │ Siapa yang paling sering memakainya?                │
│          │ [ Kasir ✓ ] [ Pembeli ] [ Terserah agent ]          │
│          ├ Keputusan Anda ───────────┬ Asumsi agent ───────────┤
│          │ • QRIS per transaksi      │ • Satu toko [Koreksi]   │
│          ├ Percakapan, 5 pesan ▾ ────┴─────────────────────────┤
└──────────┴─────────────────────────────────────────────────────┘
```

**Layar penyusun alur**
```
┌ Alur: Fitur baru ▾ ───────────────────────── [Gandakan] ───────┐
│ Brainstorm → Grill me → Spec ✋ → (+) → Ticket ✋ → Develop → … │
├────────────────────────────────────────────────────────────────┤
│ Spec      Jenis: Dokumen      Agent: Claude ▾    Model: Opus ▾ │
│           Skill: Tulis spec ▾    Butuh persetujuan: ya         │
│           Membaca: Brainstorm, Grill me                        │
└────────────────────────────────────────────────────────────────┘
```

**Layar ticket:** langkah sesuai alurnya; aktivitas agent; perubahan kode; temuan review; tombol Hentikan, Ulangi tahap, Ganti agent.

**Lainnya:** layar Setting (agent bersamaan, cegah Mac tidur, status agent), pencarian cepat ⌘K. Pengaturan agent yang lebih rinci (terpasang, login, versi) menyusul bersama agent sungguhan. Bahasa UI Indonesia, dengan istilah teknis tetap dalam bahasa Inggris **[usulan]**. Bahasa dokumen mengikuti bahasa pemilik di percakapan.

## 10a. Fitur tambahan

Pemilik mengizinkan penambahan fitur supaya komponennya terpakai. Semuanya dipilih pemilik untuk versi pertama. Layar Ruang agent, Dokumen, Kotak Butuh Anda, Jadwal, dan Project ada di desain yang disetujui.

| Fitur | Gunanya | Komponen |
|---|---|---|
| Ringkasan saat kembali | Apa yang selesai, gagal, dan menunggu sejak app terakhir dilihat | Change Summary, Number Ticker |
| Linimasa agent | Satu jalur per agent: kapan bekerja, kapan menunggu pemilik | rancangan Nail |
| Penilaian agent | Pemilik memberi 1 sampai 5 bintang pada hasil ticket; Nail menunjukkan agent mana yang paling cocok untuk tiap tahap | Rating |
| Jadwal mulai | Pekerjaan atau ulangan setelah kuota habis dimulai pada waktu yang dipilih pemilik, selama app terbuka | Date Picker, Time Picker |
| Komentar di dokumen | Komentar per bagian dokumen; "Minta revisi" mengirim semuanya ke agent | Comment Thread |
| Ruang agent | Melihat alat yang dipakai agent, mengulang yang gagal, dan mengarahkannya | Tool Call Card, Thinking Loader, Message Actions |
| Kotak Butuh Anda | Semua keputusan dari semua project di satu tempat | Decision Inbox, Filter Menu, Notification Stack |
| Halaman project | Riwayat, perbandingan mingguan, saran agent, draf kabar rilis | Pagination, Change Summary, Smart Recommendation, Email Draft |
| Label dan warna project | Menyaring pekerjaan dan ticket | Tag Input, Color Picker, Filter Menu |

Jadwal adalah permintaan pemilik, jadi tidak melanggar aturan "tidak ada yang jalan ulang tanpa diminta". Jadwal yang terlewat saat app tertutup ditanyakan dulu, tidak langsung dijalankan.

## 11. Pengujian

- `NailCore` diuji dengan `FakeAdapter` dan repo git sementara: susunan alur sah dan tidak sah, perpindahan tahap, percobaan ulang, ketergantungan, batas paralel, konflik, kuota habis, dokumen nyasar, pemulihan setelah app mati.
- `ClaudeAdapter` diuji dengan rekaman keluaran `stream-json`, ditambah satu uji nyata kecil yang dijalankan manual.
- UI memiliki mode demo dengan `FakeAdapter`, sehingga semua layar dan status bisa dilihat tanpa memakai kuota.
- Build UI dilakukan di Mac pemilik atau runner macOS GitHub Actions.

## 12. Urutan pengerjaan

1. **Fondasi dan UI demo.** Semua layar utama, termasuk penyusun alur, hidup dengan `FakeAdapter`. Pemilik menilai tampilannya sebelum lanjut.
2. **Tahap depan dengan Claude.** Jenis Percakapan, Dokumen, dan Pecah ticket; saran alur; dokumen; skill.
3. **Tahap paralel dengan Claude.** Jenis Kerja, Cek, dan Coba; Catat; worktree, izin, penggabungan. Di sini versi pertama selesai.
4. **Codex**, lalu 5. **Hermes**, masing-masing diawali verifikasi CLI-nya.

**Versi pertama berhasil kalau** pemilik membawa satu pekerjaan nyata dengan alur Fitur baru dari ide sampai digabung tanpa membuka terminal, dengan minimal dua ticket berjalan paralel dan tidak ada dokumen AI di luar `docs/ai/`. Selain itu, ia bisa menyusun satu alur sendiri dan menjalankannya.

## 13. Diserahkan ke pembuat

Format penyimpanan status, pustaka markdown dan tampilan diff, cara membuat alat izin untuk `--permission-prompt-tool`, isi rinci skill bawaan, serta struktur proyek Xcode.
