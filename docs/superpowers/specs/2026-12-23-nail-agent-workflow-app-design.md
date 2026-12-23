# Nail: satu pintu untuk semua coding agent

Status: draf, menunggu persetujuan
Nama "Nail" diambil dari nama repo dan hanya nama kerja.

Tanda **[usulan]** berarti keputusan perancang yang belum dikonfirmasi pemilik. Yang tanpa tanda berasal dari pemilik atau merupakan akibat langsung dari permintaannya.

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

- **App native Mac dengan Swift/SwiftUI**, dipilih pemilik. Target macOS 15 ke atas **[usulan]**.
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

```
Brainstorm → Grill me → Spec → Ticket ─┬→ Develop → Test → Review ─┐
 percakapan  percakapan  ✋     ✋      ├→ Develop → Test → Review ─┼→ ✋ Gabung
                                       └→ Develop → Test → Review ─┘
✋ = menunggu persetujuan pemilik
```

Satu putaran alur disebut **fitur**. Satu project dapat memiliki banyak fitur.

| Tahap | Bentuk | Hasil | Selesai ketika |
|---|---|---|---|
| Brainstorm | Percakapan | `01-brainstorm.md` | Pemilik menekan Lanjut |
| Grill me | Percakapan; agent menguji ide dengan satu pertanyaan tajam setiap kali | `02-grill.md`: keputusan, risiko, yang belum terjawab | Pemilik menekan Lanjut |
| Spec | Agent menulis, pemilik mengomentari | `03-spec.md` | Pemilik menyetujui |
| Ticket | Agent memecah spec | `tickets/T01-*.md` dan seterusnya, dengan ketergantungan | Pemilik menyetujui daftar |
| Develop | Otomatis, per ticket | Commit di branch ticket | Agent selesai dan ada perubahan |
| Test | Otomatis, per ticket | `tests/T01.md`, lulus atau gagal; tes baru di-commit ke branch ticket | Lulus |
| Review | Otomatis, per ticket | `reviews/T01.md`, lulus atau perlu perbaikan | Lulus |

**Arti Test.** Agent menulis tes untuk kriteria selesai yang belum tercakup, lalu Nail sendiri menjalankan perintah tes project. Lulus berarti perintah itu berhasil dan setiap kriteria dinilai terpenuhi. Agent Test tidak boleh memperbaiki kode produk; kesalahan dikembalikan ke Develop. Project tanpa perintah tes dinilai dari kriteria saja, dan laporannya diberi label "tanpa tes otomatis". Otomasi browser atau UI tidak termasuk versi pertama **[usulan]**.

**Cek akhir.** Setelah semua ticket digabung ke branch fitur, Nail menjalankan tes project sekali lagi pada gabungannya. Pemilik bisa menekan "Jalankan" untuk mencoba hasilnya dengan perintah jalan milik project. Kalau belum puas, pemilik menulis catatan dan Nail menjadikannya ticket baru di fitur yang sama. Kalau puas, pemilik menekan Gabung **[usulan]**.

**Aturan perpindahan**
- Tahap berikutnya menerima isi dokumen tahap sebelumnya, bukan riwayat obrolan. Inilah yang membuat agent bisa diganti antartahap.
- Tahap yang sudah selesai bisa dibuka lagi. Kalau dokumennya berubah, tahap sesudahnya ditandai "perlu ditinjau"; tidak ada yang dihapus atau dijalankan ulang otomatis.
- Test atau Review yang gagal mengembalikan ticket ke Develop bersama temuannya. Setelah 3 percobaan Develop, ticket menjadi "Butuh Anda" **[usulan]**.
- Pemilik bisa melewati tahap mana pun kecuali Ticket dan Develop **[usulan]**.
- Untuk pekerjaan kecil ada "Ticket cepat": langsung menulis satu ticket tanpa empat tahap pertama **[usulan]**.

**Mengatur alur.** Setiap tahap memiliki agent, model, dan skill yang bisa diganti, secara default untuk semua project dan bisa ditimpa per project. Di versi pertama susunan tujuh tahap ini tetap: tahap bisa dimatikan, tetapi belum bisa ditambah. Definisi tahap disimpan sebagai data supaya penambahan tahap kelak tidak membongkar mesin alur **[usulan]**.

## 6. Dokumen

```
<project>/docs/ai/
  RULES.md                      aturan project untuk semua agent
  <nama-fitur>/
    01-brainstorm.md
    02-grill.md
    03-spec.md
    tickets/T01-login.md
    tests/T01.md
    reviews/T01.md
  inbox/                        dokumen nyasar yang dipindahkan Nail
```

Lokasi `docs/ai/` adalah **[usulan]** dan bisa diganti per project.

- **Nail yang menulis dokumen, bukan agent.** Pada semua tahap kecuali Develop dan Test, agent hanya boleh membaca. Agent mengembalikan isi dokumen, lalu Nail menyimpannya. Dengan begitu dokumen tidak mungkin nyasar pada tahap itu. Laporan Test juga ditulis oleh Nail dari hasil agent.
- **Setelah Develop dan Test**, Nail memeriksa file `.md` dan `.txt` baru. Yang tidak disebut di ticket dipindahkan ke `inbox/` dan ditampilkan di UI. Pengecualian: `README`, `CHANGELOG`, `LICENSE`, `AGENTS.md`, `CLAUDE.md`, dan file yang sudah ada sebelumnya. Nail tidak pernah menghapus.
- **Dokumen lama yang sudah tercecer**: saat project ditambahkan, Nail menampilkan daftar file `.md` di luar `docs/` dan pemilik memilih mana yang dipindahkan. Tidak ada pemindahan tanpa persetujuan **[usulan]**.
- **Aturan bersama**: isi `RULES.md` disertakan di setiap tahap untuk semua agent. Nail menawarkan menambah satu blok bertanda di `AGENTS.md` dan `CLAUDE.md` yang menunjuk ke `RULES.md`, supaya aturan juga berlaku saat agent dipakai di luar Nail.
- Ticket memakai front matter: `id`, `title`, `status`, `depends_on`. Badan ticket berisi tujuan, kriteria selesai, dan file yang mungkin terkait.

## 7. Skill

- Nail membawa satu skill bawaan untuk setiap tahap, berupa folder dengan `SKILL.md` format terbuka. Skill bawaan ditulis khusus untuk Nail.
- Nail menyertakan isi skill ke instruksi tahap. Skill tidak perlu dipasang di masing-masing agent, jadi perilakunya sama ketika agent diganti. File pendukung diberikan lewat path yang boleh dibaca agent.
- UI selalu menunjukkan skill yang aktif di tahap itu. Pemilik bisa menyunting salinannya, atau mengganti dengan skill dari folder mana pun, termasuk yang sudah terpasang di `~/.claude/skills`.
- Plugin, hook, server MCP, dan aturan izin yang dipasang pemilik di Claude Code **tidak** ikut berlaku di dalam Nail. Kalau ikut, aturan izin lama bisa melewati persetujuan Nail dan skill lain bisa bersaing dengan skill tahap. Pemakaian Claude Code di luar Nail tidak berubah **[usulan]**.

## 8. Paralel, git, dan izin

**Git**
- Tiap fitur memiliki branch `nail/<fitur>` dan tiap ticket memiliki branch `nail/<fitur>-T01`. Semuanya dikerjakan di worktree di `~/Library/Application Support/Nail/worktrees/`, sehingga pekerjaan pemilik di folder project tidak terganggu.
- Di folder project, Nail hanya menulis ke `docs/ai/` tanpa diminta. Hal lain (memindahkan dokumen lama, blok di `AGENTS.md`/`CLAUDE.md`, `git init`, penggabungan akhir) hanya terjadi setelah pemilik menekan tombolnya.
- Dokumen langsung ditulis ke `docs/ai/` di folder project, jadi seketika terlihat di Finder, editor, dan agent lain. Dokumen tidak pernah masuk ke branch fitur, supaya penggabungan tidak bentrok. Pemilik meng-commit dokumen dengan satu tombol yang hanya menyertakan `docs/ai/` **[usulan]**.
- Ticket yang lulus Review digabung otomatis ke branch fitur, supaya ticket yang bergantung padanya bisa mulai. Penggabungan ke branch utama selalu menunggu pemilik **[usulan]**.
- Kalau ada konflik, agent Develop diminta menyelesaikannya satu kali di branch ticket, lalu Test dan Review diulang. Kalau masih gagal: "Butuh Anda".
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
- Brainstorm, Grill me, Spec, Ticket, Review: hanya membaca. Pencarian web boleh di empat tahap pertama.
- Develop dan Test: boleh mengubah file di worktree ticket dan menjalankan perintah yang ada di daftar izin project. Daftar awal ditebak dari project (misalnya `npm test`) dan dikonfirmasi pemilik.
- Perintah lain memunculkan permintaan izin di UI: Izinkan sekali, Izinkan untuk project ini, atau Tolak. Ticket menunggu; ticket lain tetap berjalan.
- Nail tidak pernah memakai mode yang melewati semua izin.

**Status ticket:** Antre, Develop, Test, Review, Menunggu kuota, Butuh Anda, Digabung, Dibatalkan.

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
- Dokumen di `docs/ai/` adalah sumber kebenaran untuk isi. Status proses, id sesi, dan log disimpan di `~/Library/Application Support/Nail/`.

## 10. Tampilan

**Rasa:** ruang kendali yang tenang. Gelap sebagai tampilan utama, mode terang tetap didukung. Bukan terminal, bukan papan admin **[usulan]**.

- Setiap agent memiliki warna sendiri yang konsisten di seluruh app, jadi sekali lihat ketahuan siapa mengerjakan apa. Warna selalu disertai nama.
- Alur di bagian atas adalah ciri khas app: tahap aktif menyala, dan pekerjaan terlihat mengalir ke tahap berikutnya. Gerakan hanya dipakai saat ada perubahan nyata, dan menghormati Reduce Motion.
- Keluaran agent ditampilkan sebagai ringkasan yang enak dibaca ("Mengubah 3 file", "Menjalankan tes"). Log mentah ada di balik satu klik.
- "Butuh Anda" adalah hal paling menonjol di layar, disertai notifikasi macOS dan jumlah di menu bar.

**Layar fitur**
```
┌ Project ─┬ Brainstorm ✓ → Grill ✓ → Spec ✓ → Ticket ✓ → Dev ● ─┐
│ nail     ├──────────────────────────────┬──────────────────────┤
│ toko     │ T1 Login    Claude    dev ●  │ Dokumen              │
│          │ T2 Bayar    Claude    test ● │  spec.md             │
│ Butuh    │ T3 Laporan  Claude    antre  │  tickets/ reviews/   │
│ Anda (1) │                              │  inbox (0)           │
└──────────┴──────────────────────────────┴──────────────────────┘
```

**Layar tahap percakapan**
```
┌ Project ─┬ Brainstorm ✓ → Grill ● → Spec → Ticket → Dev ───────┐
│ nail     ├ Agent: Claude ▾   Skill: Grill me ▾ ─┬───────────────┤
│          │ Siapa yang boleh menghapus           │ 02-grill.md   │
│          │ laporan yang sudah dibayar?          │ Keputusan     │
│          │                      Hanya admin.    │ • hapus: admin│
│          │ [ tulis jawaban...            ]      │ [Lanjut →]    │
└──────────┴──────────────────────────────────────┴───────────────┘
```

**Layar ticket:** langkah Develop, Test, Review; aktivitas agent; perubahan kode; temuan review; tombol Hentikan, Ulangi tahap, Ganti agent.

**Lainnya:** pengaturan agent (terpasang, login, versi), pengaturan alur per tahap, pencarian cepat ⌘K. Bahasa UI Indonesia, dengan istilah teknis tetap dalam bahasa Inggris **[usulan]**. Bahasa dokumen mengikuti bahasa pemilik di percakapan.

## 11. Pengujian

- `NailCore` diuji dengan `FakeAdapter` dan repo git sementara: perpindahan tahap, percobaan ulang, ketergantungan, batas paralel, konflik, kuota habis, dokumen nyasar, pemulihan setelah app mati.
- `ClaudeAdapter` diuji dengan rekaman keluaran `stream-json`, ditambah satu uji nyata kecil yang dijalankan manual.
- UI memiliki mode demo dengan `FakeAdapter`, sehingga semua layar dan status bisa dilihat tanpa memakai kuota.
- Build UI dilakukan di Mac pemilik atau runner macOS GitHub Actions.

## 12. Urutan pengerjaan

1. **Fondasi dan UI demo.** Semua layar utama hidup dengan `FakeAdapter`. Pemilik menilai tampilannya sebelum lanjut.
2. **Tahap depan dengan Claude.** Brainstorm sampai Ticket, dokumen, skill.
3. **Tahap paralel dengan Claude.** Develop, Test, Review, worktree, izin, penggabungan. Di sini versi pertama selesai.
4. **Codex**, lalu 5. **Hermes**, masing-masing diawali verifikasi CLI-nya.

**Versi pertama berhasil kalau** pemilik membawa satu fitur nyata dari ide sampai digabung tanpa membuka terminal, dengan minimal dua ticket berjalan paralel dan tidak ada dokumen AI di luar `docs/ai/`.

## 13. Diserahkan ke pembuat

Format penyimpanan status, pustaka markdown dan tampilan diff, cara membuat alat izin untuk `--permission-prompt-tool`, isi rinci skill bawaan, palet warna dan tipografi persisnya, serta struktur proyek Xcode.
