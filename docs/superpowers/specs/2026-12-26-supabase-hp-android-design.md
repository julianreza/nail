# Nail di dua perangkat: Mac, HP Android, dan Supabase

Status: disetujui pemilik 26 Desember 2026 (SQLite di Mac + Supabase)

Tanda **[usulan]** berarti keputusan perancang yang belum dibahas dengan pemilik.

## 1. Maksud

Pemilik ingin data Nail berada di database dan bisa dipakai dari HP Android. HP memantau pekerjaan dan menjawab yang menunggu. Agent hanya berjalan di satu Mac.

Alasannya, menurut dugaan perancang: pekerjaan tidak berhenti hanya karena pemilik sedang jauh dari Mac.

## 2. Tujuan dan batas

**Tujuan**
1. Data Nail di Mac disimpan di SQLite, termasuk alur yang sekarang hilang saat app ditutup.
2. Pekerjaan nyata bisa dipantau dari HP, dengan satu akun milik pemilik.
3. Dari HP, pemilik bisa membalas percakapan, menyetujui atau meminta revisi, mengulang yang gagal, dan memulai pekerjaan.
4. Jawaban dari HP tetap sampai walaupun Mac sedang mati. Mac menjalankannya saat Nail dibuka lagi.

**Bukan tujuan**
- Menjalankan agent di HP, server, atau Mac kedua.
- Dipakai orang lain atau tim, iPhone, dan Play Store.
- Mengunggah kode project.
- Menyusun alur, mengatur agent, mengubah tema, dan menggabung kode dari HP.

**Kegagalan walaupun secara teknis jalan**
- HP menampilkan jawaban sebagai "sudah dijalankan" padahal belum sampai ke Mac.
- Satu jawaban dijalankan dua kali, atau berlaku untuk dokumen yang sudah berubah.
- Nail di Mac tidak bisa dipakai karena internet atau Supabase bermasalah.
- Orang yang mendapat sandi akun bisa langsung memerintah agent di Mac.

## 3. Hubungan dengan rancangan lama

- `2026-12-25-nail-android-design.md`: layar, tampilan, dan cara build tetap berlaku. Bagian yang diganti adalah sambungan Tailscale (bagian 4 dan Tahap C) dan aturan bahwa HP tidak memiliki antrean keputusan.
- `2026-12-23-nail-agent-workflow-app-design.md`: "sinkronisasi cloud" tidak lagi termasuk yang dihindari. App tetap untuk satu orang.
- Kode Mac perlu diubah. Izin untuk itu diminta lewat persetujuan dokumen ini.

## 4. Pendekatan yang dipertimbangkan

| Pendekatan | Kelebihan | Kekurangan |
|---|---|---|
| **SQLite di Mac + salinan di Supabase (dipilih pemilik)** | Mac tetap jalan tanpa internet; jawaban HP bisa mengantre | Salinan percakapan dan dokumen ada di server pihak ketiga |
| Langsung ke Mac lewat Tailscale (pilihan sebelumnya) | Tidak ada data di server | Jawaban hanya bisa dikirim saat Mac menyala |
| Supabase sebagai satu-satunya tempat data | Satu tempat data | Nail di Mac berhenti saat internet putus |

## 5. Susunan

```
HP Android                Supabase                    Nail di Mac
layar  <--- baca ----  salinan pekerjaan  <--- unggah ---  SQLite
layar  --- tulis --->  keputusan          ---- ambil --->  periksa, jalankan
                       kabar ke HP                          agent + folder project
```

**Satu penulis untuk setiap data.** Mac satu-satunya yang mengubah status pekerjaan. HP hanya menambah baris di tabel `decisions`. Dengan begitu tidak ada dua versi yang harus digabung.

**SQLite di Mac adalah sumber kebenaran.** Mac tidak membaca balik salinan di Supabase. Kalau salinannya rusak atau hilang, Mac mengunggah ulang semuanya.

## 6. Penyimpanan di Mac

- Pustaka **GRDB** di target terpisah, misalnya `NailStore`, supaya `NailCore` tetap tanpa pustaka luar dan tesnya tetap bisa berjalan di Linux **[usulan]**.
- File: `~/Library/Application Support/com.julianreza.nail/nail.sqlite`, dengan izin folder yang sama seperti sekarang.
- Isi: project, alur, pekerjaan, pesan, komentar, dokumen, riwayat, antrean unggah, dan keputusan yang sudah diproses. Data yang jarang dicari sendiri, seperti desain dan pertanyaan, boleh tetap JSON di baris pekerjaan.
- Perubahan data dan catatan antrean unggahnya disimpan dalam satu transaksi, jadi tidak ada perubahan yang lupa diunggah.
- Yang tetap di tempatnya: `docs/ai/*.md`, setelan kecil di preferensi macOS, dan kunci Stitch di Keychain.
- Pekerjaan contoh tidak disimpan dan tidak diunggah, seperti sekarang.

**Pindah dari JSON.** Saat pertama dibuka, Nail membaca `projects.json` dan `jobs/*.json`, memasukkannya dalam satu transaksi, lalu mencocokkan jumlah dan id-nya. Setelah cocok, file lama dipindah ke folder `cadangan-json/`, tidak dihapus. Kalau gagal, file lama tidak disentuh dan pemilik diberi tahu. File yang rusak dilaporkan seperti sekarang.

## 7. Data di Supabase

| Tabel | Isi | Penulis |
|---|---|---|
| `devices` | Nama perangkat, jenis, sesi, terakhir terlihat, token kabar | Tiap perangkat untuk barisnya sendiri |
| `projects` | Id dan nama | Mac |
| `workflows` | Alur yang bisa dipilih dari HP | Mac |
| `jobs` | Judul, permintaan, status tahap, ticket, nomor versi | Mac |
| `messages` | Percakapan per tahap, termasuk pertanyaan agent | Mac |
| `documents` | Isi dokumen per tahap dan nomor versinya | Mac |
| `comments` | Komentar dokumen dan ticket | Mac |
| `runs` | Riwayat jalan agent | Mac |
| `attention` | Yang menunggu pemilik dan tindakan yang boleh dilakukan | Mac |
| `decisions` | Jawaban dari HP dan hasilnya | HP menambah, Mac mengisi hasil |

Mac mengisi `attention` dari fungsi `attention(in:)` yang sudah ada, supaya aturannya tidak ditulis ulang di Kotlin.

**Tidak diunggah:** kode project, letak folder di Mac, kunci Stitch, id sesi Claude, log aktivitas, isi `RULES.md`, dan gambar desain. Potongan kode atau rahasia yang tertulis di percakapan atau dokumen **tetap ikut terunggah**.

**Penghapusan** ditandai di kolom `deleted_at`, supaya HP ikut mengetahuinya.

## 8. Keputusan dari HP

| Keputusan | Berlaku kalau | Di Mac menjadi |
|---|---|---|
| Balas percakapan | Tahapnya menunggu pemilik dan agent tidak sedang menjawab | `say` |
| Lanjut dari percakapan | Versi draf sama dengan yang dibaca | `acceptConversation` |
| Setujui dokumen atau daftar ticket | Versinya sama dengan yang dibaca | `.approved` |
| Minta revisi dengan catatan | Versinya sama dengan yang dibaca | komentar, lalu `requestRevision` |
| Ulangi yang gagal | Statusnya masih gagal | `.stageRerun` atau `.ticketRetried` |
| Mulai pekerjaan | Project dan alurnya masih ada | `startJob` |

Keputusan yang syaratnya tidak terpenuhi ditolak dengan alasan, misalnya "Dokumennya sudah berubah. Baca versi terbaru."

Dua hal yang ditemukan di kode sekarang:
- Kalau file di `docs/ai/` bentrok dengan versi Nail, revisi tidak bisa dikirim sebelum bentroknya selesai. Keputusan HP pada keadaan itu ditolak dengan "Selesaikan file yang bentrok di Mac".
- `startJob` sekaligus memindahkan layar Mac dan menutup jendela Pekerjaan baru. Pekerjaan yang dimulai dari HP tidak boleh mengganggu layar yang sedang dipakai di Mac.

**Perjalanan satu keputusan**

```
menunggu Mac --> diambil --> sudah dijalankan
      |              '-----> ditolak (dengan alasan)
      '--> dibatalkan dari HP
```

1. HP membuat id keputusan sebelum mengirim. Kiriman ulang dengan id yang sama tidak membuat baris baru.
2. Mac mengambil keputusan hanya kalau statusnya masih "menunggu Mac". Pembatalan dari HP memakai syarat yang sama, jadi hanya satu yang berhasil.
3. Mac mencatat id keputusan di SQLite dalam transaksi yang sama dengan perubahan pekerjaannya. Kalau Nail mati di tengah jalan, keputusan diperiksa lagi saat dibuka, dan id yang sudah tercatat tidak dijalankan ulang. Agent baru mulai setelah transaksi itu selesai; kalau Nail mati sebelum agent selesai, tahapnya tampil sebagai terhenti dan bisa diulang, seperti sekarang.
4. Mac mengirim hasilnya. Kartu di HP baru hilang setelah statusnya "sudah dijalankan".

Keputusan di Mac dan HP diproses satu per satu oleh Mac. Yang pertama sah berlaku; yang kedua ditolak dengan keterangan "Sudah dijawab di tempat lain".

**Izin menjalankan perintah belum termasuk.** Claude di Nail sekarang dijalankan tanpa permintaan izin, dan pekerjaan nyata berhenti di rencana ticket. Jenis keputusan ini baru dirancang saat tahap Develop dibuat. Aturan minimalnya: perintah tampil utuh, hanya berlaku untuk satu kali jalan yang sama, dan memiliki batas waktu.

**Desain UI** hanya diberitahukan di HP, dengan keterangan "Lanjutkan di Mac", karena gambarnya tidak diunggah **[usulan]**.

## 9. Login dan perangkat

**Email dan sandi [usulan, berubah dari usulan awal].** Kode lewat email yang disebut sebelumnya tidak cocok untuk project Supabase gratis yang baru: template emailnya tidak bisa diubah untuk mengirim kode kecuali memakai layanan email sendiri, dan email bawaannya dibatasi 2 per jam. Dengan email dan sandi, tidak perlu layanan email.

- Akun dibuat sekali oleh pemilik di dashboard Supabase. Pendaftaran umum dimatikan.
- Sandi tidak disimpan app. Mac menyimpan sesi di Keychain; Android menyimpannya terenkripsi dengan Android Keystore dan mengecualikannya dari cadangan HP.
- Tanda tangan Nail di Mac berubah setiap build. Sesi perlu disimpan dengan cara yang tidak memunculkan izin Keychain setiap kali, seperti `StitchKey`.

**Memasangkan HP.** Login saja belum cukup untuk memberi perintah:
1. HP login dan menampilkan kode pendek.
2. Nail di Mac menampilkan permintaan dengan kode yang sama. Pemilik menekan Izinkan di Mac.
3. Mac menyimpan daftar perangkat yang diizinkan di SQLite, bukan di Supabase, dan menolak keputusan dari sesi lain.

Id sesi diisi server dari token login, bukan dikirim oleh app. Kalau HP login ulang, HP perlu dipasangkan lagi.

**HP hilang.** Cabut HP di Setting Mac, lalu ganti sandi dan keluarkan semua sesi. Keputusan dari HP itu langsung ditolak oleh Mac. Sesi yang masih berlaku mungkin tetap bisa membaca data sampai token aksesnya habis.

## 10. Keamanan data

- RLS aktif di semua tabel. Setiap baris memiliki `user_id`, dan aturan baca maupun tulis mencocokkannya dengan akun yang login.
- Hak akses diberikan satu per satu untuk pengguna yang login. Pengunjung tanpa login tidak mendapat akses ke tabel mana pun.
- HP hanya boleh mengisi kolom isi keputusan. Perubahan status lewat fungsi atau aturan yang memeriksa status sebelumnya.
- App hanya memuat alamat project dan publishable key. Secret key tidak pernah masuk ke app atau repo, karena repo GitHub-nya publik.
- Alamat project dan publishable key diisi saat build, bukan ditulis di repo **[usulan]**. Keduanya bukan rahasia, tetapi tidak perlu disebar.
- Data dienkripsi saat dikirim, tetapi **tidak dienkripsi dari ujung ke ujung**. Pihak yang mengelola database secara teknis bisa membacanya.
- Lokasi server: Singapura **[usulan]**.

## 11. Saat ada gangguan

| Keadaan | Yang terjadi |
|---|---|
| Mac tanpa internet | Nail tetap bekerja; perubahan mengantre dan diunggah nanti |
| HP tanpa internet | Data terakhir tetap bisa dibaca dengan waktunya; tombol kirim mati; teks yang diketik tersimpan |
| Mac mati | HP menampilkan "Mac terakhir tersambung pukul ..."; keputusan mengantre |
| Sambungan langsung putus | App memuat ulang data saat tersambung atau dibuka; tidak mengandalkan sinyal langsung saja |
| Login habis masa berlakunya | Mac tetap bekerja secara lokal dan meminta login |
| Supabase dijeda atau hilang | Mac tetap bekerja; semua data bisa diunggah ulang |

Supabase dapat menjeda project gratis yang aktivitasnya rendah selama 7 hari, dan paket gratis tidak memiliki cadangan harian. Karena itu data utama tetap di Mac, dan file SQLite tetap perlu ikut dicadangkan, misalnya dengan Time Machine.

## 12. Kabar di HP

Saat ada baris baru di `attention`, Supabase mengirim kabar lewat Firebase Cloud Messaging **[usulan]**. Ini memerlukan project Firebase milik pemilik. Isinya hanya umum, misalnya "Ada 1 yang menunggu Anda", tanpa isi dokumen atau nama project. Kunci Firebase disimpan sebagai rahasia di Supabase.

Ini menggantikan layanan latar Android di rancangan lama, jadi HP tidak perlu terus tersambung.

## 13. Urutan pengerjaan

| Tahap | Hasil yang bisa dicoba | Yang perlu dari pemilik |
|---|---|---|
| 1. SQLite di Mac | Dua pekerjaan lama tetap ada; alur yang diubah bertahan setelah app dibuka lagi | Persetujuan dokumen ini |
| 2. Supabase dan login di Mac | Pekerjaan terlihat di Supabase; internet putus tidak mengganggu Nail | Project Supabase dan akun |
| 3. App Android dengan data contoh | Semua layar bisa dinilai di HP | Izin push, kunci tanda tangan |
| 4. HP tersambung | Memantau dan menjawab pekerjaan sungguhan | Memasangkan HP |
| 5. Kabar | HP berbunyi saat ada yang menunggu | Project Firebase |

Setiap tahap memiliki rencana pengerjaan sendiri dan bisa dipakai sebelum tahap berikutnya dimulai. Layar Android tetap mengenal `NailSource`; `CloudSource` menggantikan `MacSource`.

## 14. Pengujian

- **Pindah data:** JSON lama masuk utuh, dijalankan dua kali tidak menggandakan, file rusak dibiarkan, dan kegagalan di tengah tidak mengubah file lama.
- **Keputusan:** kiriman ganda, versi dokumen lama, dibatalkan saat diambil, Nail mati setelah mengambil, dan dua jawaban untuk hal yang sama.
- **Akses:** akun lain dan pengunjung tanpa login tidak bisa membaca atau menulis; HP tidak bisa mengubah pekerjaan lewat jalur normal app; keputusan dari HP yang belum dipasangkan ditolak.
- **Gangguan:** internet putus saat mengunggah, lalu data di server sama dengan Mac setelah tersambung.
- Tes otomatis memakai Supabase lokal atau tiruan, tidak menyentuh project dan data pemilik.

**Berhasil kalau** pemilik bisa menutup Nail di Mac, menyetujui satu dokumen dari HP, melihat "menunggu Mac", membuka Nail lagi, lalu melihat pekerjaannya lanjut dan HP berubah menjadi "sudah dijalankan".

## 15. Diserahkan ke pembuat

- Rincian kolom, indeks, nama fungsi, dan bentuk JSON.
- Versi pustaka. Per 26 Desember 2026, versi besar baru pustaka Swift (v3) dan Kotlin (v4) dari Supabase masih alpha. Pakai versi stabil sebelumnya dan kunci versinya.
- Cara memberi tahu perubahan secara langsung, selama app juga memuat ulang data saat tersambung kembali.
- Jarak waktu menggabung perubahan sebelum diunggah.

## 16. Sumber batasan Supabase

- Template email paket gratis: <https://supabase.com/changelog/46599-changes-to-email-template-customisation-on-free-tier>
- Batas email bawaan: <https://supabase.com/docs/guides/auth/auth-smtp>
- Jeda project: <https://supabase.com/docs/guides/deployment/going-into-prod>
- Cadangan: <https://supabase.com/docs/guides/platform/backups>
- Hak akses tabel: <https://supabase.com/docs/guides/api/securing-your-api>
- Pustaka Kotlin dan Swift: <https://supabase.com/changelog/supabase-kt-v4-alpha>, <https://supabase.com/changelog/supabase-swift-v3-alpha>
