# Tim: peran yang memegang tahap

Status: disetujui pemilik 31 Desember 2026

Butir bertanda **[usulan]** adalah keputusan perancang yang belum dibahas satu per satu dengan pemilik.

## 1. Maksud

Pemilik ingin beberapa agent yang berbeda di Nail, seperti PM, Tech Lead, Developer, dan QA. Sekarang semua tahap dikerjakan "Claude" dengan nama yang sama, dan pemilik tidak bisa menulis cara kerjanya.

Setelah ini, setiap tahap dipegang sebuah peran. Peran punya nama, cara kerja yang ditulis pemilik, dan model. Cara kerja QA cukup ditulis sekali dan berlaku di semua alur.

Dugaan alasannya **[usulan]**: hasil tiap tahap lebih tajam karena dikerjakan dengan sudut pandang berbeda, dan pemilik bisa melihat siapa yang sedang bekerja.

## 2. Tujuan dan batas

**Tujuan**
1. Pemilik bisa mengubah cara sebuah peran bekerja tanpa menyentuh alur atau skill.
2. Di layar pekerjaan terlihat peran mana yang sedang bekerja.
3. Nail langsung berisi tim yang siap dipakai.

**Bukan bagian ini**
- Peran yang saling berdiskusi. Pemilik memilih belum.
- Menyambungkan Codex dan Hermes ke project nyata. Semua peran memakai agent tahapnya, yaitu Claude, atau Stitch untuk Desain UI kalau dinyalakan.
- Menulis skill sendiri. Skill bawaan tiap tahap tetap dipakai.
- Tim yang berbeda per project.
- Mengirim peran ke Supabase. Itu ikut dirancang bersama app Android.
- Mengelompokkan Linimasa dan nilai bintang menurut peran. Keduanya tetap menurut agent.

**Kegagalan walaupun secara teknis jalan**
- Cara kerja membuat hasil tahap tidak terbaca Nail, atau melonggarkan izin dan sandbox.
- Pekerjaan yang sedang berjalan berubah perilaku karena tim diubah.
- Alur yang pernah diubah pemilik kehilangan setelannya.
- Peran hanya menjadi nama baru, sedangkan cara kerjanya tidak sampai ke agent.

## 3. Pilihan yang dipertimbangkan

**Cara membangun**

| Cara | Untung | Rugi |
|---|---|---|
| **Satu daftar tim** (dipilih pemilik) | Peran diatur sekali untuk semua alur; skill yang sudah teruji tetap dipakai | Perlu satu layar baru |
| Peran ditulis di tiap tahap | Paling cepat dibuat | Peran yang sama harus diubah di beberapa tempat |
| Peran menggantikan skill | Setelannya paling sedikit | Skill yang sudah diuji dengan Claude asli hilang |

**Layar.** Dipilih pemilik: "Daftar dan rincian", dengan tahap dibagi lewat layar Alur. Yang lain: "Kartu tim" (semua peran terbaca sekaligus, tetapi susunannya bergeser) dan "Jalur tahap" (pembagiannya paling jelas, tetapi padat dan hanya satu alur sekaligus).

## 4. Layar Tim

Menu "Tim" ada di sidebar, tepat di bawah "Alur" **[usulan]**.

```
Tim                                              [+ Tambah peran]
5 peran, berlaku untuk semua alur

                      ╭───────────────────────────────────────────╮
  ◇ PM                │  ◇ QA                                     │
    Brainstorm, …     │  Nama   [ QA                    ]         │
  ◇ Desainer          │                                           │
    Desain UI         │  Cara kerja                               │
  ◇ Tech Lead         │  ┌─────────────────────────────────────┐  │
    Ticket, Review    │  │ Anggap hasilnya belum benar sampai  │  │
  ◇ Developer         │  │ terbukti. Coba input kosong, …      │  │
    Develop           │  └─────────────────────────────────────┘  │
╭─────────────────────╯  Model  [ Bawaan Claude ▾ ]               │
│ ◇ QA                                                            │
│   Test              ╮  Tahap yang dipegang                      │
╰─────────────────────╯  Fitur baru        (Test)                 │
                      │  Perbaiki bug      (Test)                 │
                      │  Perubahan kecil   (Test)                 │
                      │                                           │
                      │  [Hapus peran]    Berlaku untuk pekerjaan │
                      │                   baru                    │
                      ╰───────────────────────────────────────────╯
```

- **Kiri:** simbol, nama, dan tahap yang dipegang. Peran yang dipilih menyatu dengan panel kanan, dan lekukannya berpindah dengan gerakan cair yang sudah ada.
- **Kanan:** simbol, nama, cara kerja, model, dan tahap yang dipegang di setiap alur.
- Peran dibedakan dengan simbol dan nama, bukan warna. Simbolnya dipilih dari sekumpulan kecil simbol yang disediakan.
- Menekan sebuah tahap membuka alur itu di layar Alur. Di layar Tim, tahap tidak bisa dipindahkan.
- Di gambar contoh ada isian Agent. Isian itu ditiadakan karena sekarang hanya ada satu pilihan, dan ditambahkan saat Codex atau Hermes tersambung **[usulan]**.

### 4.1 Mengubah, menambah, menghapus

- **Mengubah** tersimpan sendiri, tanpa tombol Simpan **[usulan]**. Yang gagal tersimpan dikabarkan dan dicoba lagi, sama seperti alur.
- **Nama** wajib diisi, tidak boleh kembar, dan tidak boleh "Anda", karena itu nama pemilik di rel tahap. Nama yang belum sah ditandai dan belum disimpan; nama terakhir yang sah tetap dipakai.
- **Cara kerja** boleh kosong. Peran itu lalu hanya memberi nama dan model.
- **Model:** Bawaan Claude, Opus, Sonnet, Haiku, atau nama lain yang diketik.
- **Tambah peran** membuat "Peran baru" (atau "Peran baru 2") yang belum memegang tahap, dengan keterangan bahwa tahapnya diberikan di layar Alur dan tombol untuk membukanya.
- **Hapus peran** meminta konfirmasi dan menyebutkan tahap yang dipegangnya. Tahap itu menjadi "Tanpa peran". Penghapusan bisa diurungkan, dan tahapnya kembali seperti semula.
- **Kembalikan bawaan** muncul di peran bawaan yang sudah diubah **[usulan]**. Peran bawaan yang dihapus bisa dipulihkan dari layar Tim.
- Semua peran boleh dihapus. Layar Tim lalu menawarkan "Pulihkan tim bawaan", dan semua tahap bekerja seperti sekarang.

### 4.2 Tim bawaan **[usulan]**

| Peran | Tahap | Cara kerja |
|---|---|---|
| PM | Brainstorm, Grill me, Spec, Catat | Utamakan masalah pemakai, bukan fiturnya. Pilih versi paling kecil yang sudah berguna. Kalau ada yang belum jelas, tanyakan akibatnya bagi pemakai, bukan teknologinya. |
| Desainer | Desain UI | Ikuti gaya yang sudah ada di project. Di setiap layar, satu hal paling penting harus terlihat lebih dulu. Tulis teks tombol dengan kata kerja yang jelas. |
| Tech Lead | Ticket, Review | Jaga susunannya tetap sederhana. Pecah pekerjaan supaya setiap ticket bisa dicoba sendiri. Tolak perubahan yang tidak diminta. |
| Developer | Develop, Cari penyebab | Ubah sesedikit mungkin dan ikuti cara yang sudah dipakai project. Tulis tes untuk setiap perilaku yang berubah. |
| QA | Test | Anggap hasilnya belum benar sampai terbukti. Coba input kosong, salah, dan ganda. Laporkan cara mengulang setiap kesalahan. Yang dihitung kesalahan hanya yang melanggar permintaan atau bisa terjadi saat dipakai wajar. |

Coba tetap milik "Anda" dan tidak bisa diberi peran.

Skill yang belum dipakai alur bawaan: Riset ke PM; Cek keamanan dan Cek performa ke Tech Lead.

Semua peran bawaan memakai model "Bawaan Claude", bukan Opus dan Sonnet seperti di gambar. Dengan begitu pemakaian kuota tidak berubah sampai pemilik memilih sendiri.

## 5. Layar Alur

Pengatur tahap mendapat pilihan **Peran**, berisi semua peran dan "Tanpa peran". Pilihan ini tidak ada untuk tahap Coba. Isian lain tetap ada.

- Isian Model yang kosong menampilkan asalnya, misalnya "Ikut QA: Sonnet". Model yang diisi di tahap mengalahkan model peran.
- Model peran hanya dipakai kalau agent tahapnya Claude.
- Tahap yang baru disisipkan mendapat peran bawaan menurut skill-nya (bagian 4.2), selama peran itu masih ada.
- Di bawah nama tahap, rel menampilkan nama peran. Tahap tanpa peran menampilkan nama agent seperti sekarang.

Layar "Ubah alur pekerjaan" dan penyusun alur di Pekerjaan baru memakai pengatur yang sama. Aturan tahap mana yang masih bisa diubah tidak berganti.

## 6. Di layar pekerjaan

Nama dan simbol peran menggantikan nama agent di tempat yang menunjukkan siapa yang bekerja: rel tahap, kartu ticket, percakapan ("PM sedang berpikir"), panel chat, permintaan izin, tombol kirim komentar, log aktivitas, dan menu bar.

Nama agent tetap dipakai di:
- pesan yang memang tentang agentnya: kuota habis, belum login, belum terpasang, dan belum tersambung;
- Setting, Linimasa, dan nilai bintang;
- rincian ticket, yang menampilkan peran, agent, dan model: "QA · Claude · Sonnet".

Saat ticket pindah tahap, nama perannya ikut berganti. Ticket yang sudah digabung memakai peran tahap Develop, sama dengan aturan agent sekarang.

## 7. Cara kerja sampai ke agent

Untuk Claude, instruksi tahap mendapat bagian "Peran Anda" berisi nama peran dan cara kerjanya, sebelum bagian skill. Kalau isinya bertentangan, urutan yang menang **[usulan]**:

1. Izin, sandbox, dan bentuk hasil dari Nail. Ini dijaga Nail sendiri, tidak bergantung pada kepatuhan agent.
2. Aturan project.
3. Cara kerja peran.
4. Skill bawaan.

Urutan 2 sampai 4 ditulis di instruksinya. Cara kerja tidak bisa menambah alat atau izin.

Percakapan yang dilanjutkan tidak mengirim ulang cara kerjanya, karena sudah ada di riwayat. Kalau riwayatnya hilang dan sesi dibuka ulang, cara kerja ikut dikirim lagi.

Untuk Stitch, cara kerja ikut dikirim sebagai arahan saat merancang layar, tetapi tidak saat merevisi komentar, supaya bagian yang tidak dikomentari tidak berubah **[usulan]**.

Peran tidak mengubah apa yang dibaca tahap. Yang berpindah antar tahap tetap dokumen.

## 8. Data

- Yang disimpan hanya perubahan pemilik terhadap tim bawaan, sama seperti alur. Teks bawaan yang tidak disentuh ikut diperbaiki di versi berikutnya.
- Tahap di alur menunjuk peran lewat id. Id peran yang sudah tidak ada dianggap "Tanpa peran"; alurnya tidak ditulis ulang. Id peran buatan pemilik tidak pernah dipakai lagi oleh peran lain.
- **Pekerjaan menyimpan salinan perannya sendiri** sejak dibuat, seperti salinan alurnya. Mengubah, menamai ulang, atau menghapus peran tidak mengubah pekerjaan yang sudah ada. Memilih peran lewat "Ubah alur pekerjaan" mengambil isi terbaru peran itu; tahap yang tidak disentuh tetap memakai salinan lamanya.
- **Pekerjaan lama** tidak punya peran dan tetap menampilkan "Claude". Isian barunya opsional, jadi data lama tetap terbaca.
- **Pekerjaan contoh** memakai tim bawaan.
- **Alur yang pernah diubah pemilik** mendapat peran satu kali, saat versi ini pertama dibuka, menurut skill tiap tahap. Isi lainnya tidak disentuh, dan alur tersimpan yang tidak terbaca dibiarkan. Setelah itu, "Tanpa peran" yang dipilih pemilik tidak diisi lagi.
- Pengisian itu dan catatan bahwa sudah dilakukan ditulis bersamaan, jadi app yang tertutup di tengahnya tidak meninggalkan keadaan setengah jadi.
- Tim tersimpan yang rusak disalin ke berkas cadangan sebelum diganti, sama seperti alur. Sementara itu tim bawaan yang dipakai.
- Tidak ada yang baru dikirim ke Supabase.

## 9. Bagian kode yang tersentuh

| Bagian | Perubahan |
|---|---|
| `NailCore/Workflow.swift` | Id peran di `Stage`; pembagian bawaan |
| `NailCore`, berkas baru | Peran, tim bawaan, dan perubahan pemilik terhadapnya |
| `NailCore/WorkflowDraft.swift` | Peran untuk tahap yang disisipkan |
| `NailCore/Job.swift`, `Presentation.swift` | Salinan peran di pekerjaan; nama dan simbol pelaksana tahap |
| `NailCore/Claude/ClaudeCommand.swift`, `Stitch.swift` | Bagian "Peran Anda"; model peran |
| `NailStore/Schema.swift`, `NailDatabase.swift` | Migrasi `v4` untuk tim |
| `NailApp/AppModel.swift`, `AppProjects.swift` | Menyimpan tim, pengisian pertama, membuat pekerjaan |
| `Views`, berkas baru, dan `MenuStrip.swift` | Layar Tim dan menunya |
| `StageInspector.swift`, `WorkflowEditorView.swift`, `NewJobSheet.swift` | Pilihan Peran |
| Tampilan di bagian 6 | Nama peran |

## 10. Pemeriksaan

1. Tes instruksi: cara kerja ikut terkirim di setiap jenis tahap; tidak ada bagian "Peran Anda" untuk tahap tanpa peran atau cara kerja kosong; izin dan alat sama persis dengan dan tanpa peran.
2. Tes model: tahap mengalahkan peran, peran mengalahkan bawaan, dan agent selain Claude tidak menerima model peran.
3. Tes salinan: mengubah dan menghapus peran tidak mengubah pekerjaan yang sudah ada.
4. Tes data: pekerjaan dan alur dari versi sebelumnya terbaca; pengisian pertama hanya sekali dan hanya mengisi peran; tim yang rusak disalin dulu.
5. Tes bahwa baris yang dikirim ke Supabase tidak berubah.
6. Foto terang dan gelap: layar Tim, peran baru, nama kembar, tim kosong, cara kerja panjang, jendela sempit, pengatur tahap, dan layar pekerjaan.
7. Uji klik di jendela tersembunyi: ubah, tambah, hapus, urungkan, dan buka alur dari sebuah tahap.
8. Kontras teks minimal 4,5 banding 1; daftar peran bisa dipakai dengan papan ketik dan VoiceOver; Reduce Motion tanpa gerakan.
9. Satu pekerjaan kecil dengan Claude asli, memakai cara kerja yang akibatnya mudah dilihat, untuk memastikan cara kerja benar-benar diikuti dan hasilnya tetap terbaca Nail. Ini memakai kuota, jadi menunggu izin pemilik.

## 11. Diserahkan ke pembuat

Bentuk data salinan peran, daftar simbol, susunan di jendela sempit, jeda sebelum ketikan disimpan, bunyi kalimat urutan di instruksi, ukuran dan jarak, serta urutan pengerjaan.
