# Nail untuk Android: menjawab agent dari HP

Status: menunggu persetujuan pemilik

Tanda **[usulan]** berarti keputusan perancang yang belum dibahas satu per satu dengan pemilik. Yang tanpa tanda berasal dari pemilik atau merupakan akibat langsung dari pilihannya.

## 1. Maksud

Pemilik ingin memakai Nail dari HP Android, tersambung ke Nail di Mac. Alasannya, menurut dugaan perancang yang belum dibantah pemilik: pekerjaan tidak berhenti hanya karena pemilik sedang jauh dari Mac.

Agent, kode, dan dokumen tetap di Mac. HP menampilkan keadaannya dan mengirim keputusan.

## 2. Tujuan dan batas

**Tujuan**
1. Memantau pekerjaan dan ticket.
2. Menjawab yang menunggu: izin perintah, persetujuan dokumen, pertanyaan agent.
3. Mengobrol dengan agent di tahap Percakapan.
4. Memulai pekerjaan baru.

**Bukan tujuan**
- Menjalankan agent, git, atau tes di HP.
- Menyusun alur, mengatur agent, mengubah kode, dan menggabung ke branch utama. Semua tetap di Mac **[usulan]**.
- Play Store dan AAB, versi iPhone, tablet, dan dipakai orang lain **[usulan]**.

**Kegagalan walaupun secara teknis jalan**
- Keputusan dari HP tampak terkirim padahal tidak sampai ke Mac.
- Data contoh disangka data sungguhan.
- Tampilannya terasa seperti app Android biasa, bukan Nail.

## 3. Batasan

- Kotlin, tanpa Android Studio. Hasilnya file APK yang langsung bisa dipasang.
- Kode Mac (`Sources/`, `Tests/`, `Package.swift`, `scripts/`, `mac.yml`) tidak diubah. Tahap B dan C di bagian 5 memerlukan izin baru dari pemilik.
- Mac pemilik memiliki RAM 8 GB dan sisa disk sekitar 16 GB, tanpa Java dan Android SDK.
- Repo GitHub-nya **publik**. Kode Android dan APK hasil build bisa dilihat orang lain, jadi keduanya tidak boleh berisi alamat Mac, token, atau data project.

## 4. Pendekatan yang dipertimbangkan

**Sambungan**

| Pendekatan | Kelebihan | Kekurangan |
|---|---|---|
| **Langsung ke Mac lewat Tailscale (dipilih pemilik)** | Tidak ada data Nail yang disimpan di server; tidak perlu sewa server | Mac harus menyala dan Nail terbuka; app harus jalan di latar untuk memberi notifikasi |
| Perantara cloud | Notifikasi lebih andal; pesan bisa antre | Dokumen dan obrolan lewat pihak ketiga |
| Agent di server | Tidak bergantung pada Mac | Mesin Nail harus dibuat ulang untuk server; ada biaya sewa |
| Wi-Fi rumah saja | Paling sederhana | Putus saat pemilik keluar rumah |

Tailscale memerlukan akun. Kalau jalur langsung tidak bisa dibuat, lalu lintasnya bisa melewati relay Tailscale dalam keadaan terenkripsi, tanpa disimpan.

**Tempat build**

| Pendekatan | Kelebihan | Kekurangan |
|---|---|---|
| **GitHub Actions (disarankan perancang)** | Mac tidak perlu dipasangi apa-apa | Setiap percobaan harus di-push dan menunggu server |
| Alat terminal di Mac | Build ulang lebih cepat | Memakai beberapa GB disk dan membebani RAM |

## 5. Urutan pengerjaan

| Tahap | Isi | Syarat |
|---|---|---|
| **A. App Android dengan data contoh** | Semua layar di bagian 6, bisa dipasang dan dicoba | Persetujuan dokumen ini |
| B. Agent sungguhan di Mac | Rencana 2 dan 3 di rancangan utama Nail | Izin mengubah kode Mac |
| C. Sambungan | Pintu di Nail Mac, pemasangan HP, notifikasi | Tahap B, izin mengubah kode Mac, dan rancangan rinci sendiri |

**Dokumen ini meminta persetujuan untuk Tahap A.** Bagian 8 hanya mencatat arah Tahap C supaya Tahap A tidak salah bentuk.

## 6. Layar

Navigasi bawah berisi tiga menu: **Butuh Anda**, **Pekerjaan**, **Setting**. Tombol **Pekerjaan baru** ada di layar Pekerjaan. App terbuka di Butuh Anda **[usulan]**.

```
┌ Butuh Anda ──── contoh ┐  ┌ Pembayaran QRIS ───────┐
│ nail · T03 Laporan     │  │ Spec ✓ ─ Ticket ✓ ─    │
│ Claude ingin menjalan- │  │ Develop ● ─ Test ─ ... │
│ kan perintah:          │  │                        │
│ npm install chart-lib  │  │ T01 Login     Test     │
│ [ Tolak ] [ Izinkan ]  │  │ T02 Bayar     Develop  │
│                        │  │ T03 Laporan   Butuh    │
│ toko · Spec            │  │               Anda     │
│ Menunggu persetujuan   │  │ T04 Rekap     Antre    │
│ [ Baca dokumen ]       │  │                        │
│                        │  │ Dokumen                │
│                        │  │ Brainstorm · Spec · …  │
├────────────────────────┤  ├────────────────────────┤
│ Butuh(2) Pekerjaan Set │  │ Butuh(2) Pekerjaan Set │
└────────────────────────┘  └────────────────────────┘

┌ Grill me · Claude ─────┐  ┌ Pekerjaan baru ────────┐
│ Siapa yang boleh       │  │ Mau mengerjakan apa?   │
│ menghapus laporan?     │  │ [ tulis ide...       ] │
│           Hanya admin. │  │ Project   nail ▾       │
│ [ Lihat draf ]         │  │ Alur      Fitur baru ▾ │
│ [ tulis jawaban... ] ➤ │  │ Ini tampak hal baru... │
│ [ Lanjut ke Spec ]     │  │ [ Mulai ]              │
└────────────────────────┘  └────────────────────────┘
```

**Susunan Butuh Anda: tetes dan daftar ringkas** (dipilih pemilik 25 Desember 2026 dari tiga gambar; yang lain: daftar kartu, dan satu kartu besar setiap kali). Susunan ini menggantikan sketsa Butuh Anda di atas.
- Tetes hijau laut yang terus beriak berada di atas, berisi jumlah yang menunggu.
- Di bawahnya daftar ringkas. Yang teratas terbuka lengkap dengan tombolnya; sisanya satu baris dan terbuka saat disentuh.
- Saat satu hal terjawab, satu butir lepas dari tetes dan angkanya turun. Kalau kosong, tetesnya mengecil dan tenang **[usulan]**.
- Saat daftar digulir, tetesnya menyusut ke atas **[usulan]**. Riaknya berhenti saat app tidak terlihat atau animasi HP dimatikan.

**Butuh Anda.** Isinya mengikuti jenis yang sudah ada di Nail Mac:

| Yang menunggu | Tindakan di HP |
|---|---|
| Izin menjalankan perintah | Izinkan sekali atau Tolak. Perintah selalu ditampilkan utuh. "Izinkan untuk project ini" hanya di Mac **[usulan]** |
| Persetujuan dokumen atau daftar ticket | Baca, lalu Setujui atau Minta revisi dengan catatan. Tombolnya ada di layar dokumen, bukan di kartu, supaya tidak disetujui tanpa dibaca **[usulan]** |
| Balasan percakapan | Buka obrolan |
| Kuota habis, tahap gagal, atau ticket mentok | Lihat alasannya, lalu Ulangi |
| Coba dan Gabung | Hanya diberi tahu, dengan keterangan "Lanjutkan di Mac" |

**Pekerjaan.** Daftar pekerjaan, dan layar rincinya: rel alur, ticket, serta dokumen. Ticket bisa dibuka untuk melihat aktivitas dan temuan review.

**Obrolan.** Pesan, tanda agent sedang berpikir, draf dokumen, dan tombol Lanjut. Teks yang belum dikirim disimpan per tahap.

**Pekerjaan baru.** Pemilik menulis ide dan memilih project yang sudah ada. Alur disarankan beserta alasannya, dengan aturan kata kunci yang sama seperti di Mac, dan bisa diganti. Pekerjaan hanya dimulai setelah pemilik menekan Mulai.

**Setting.** Tema (ikut HP, terang, gelap), versi app, dan status sambungan. Pada Tahap A tertulis "Data contoh, belum tersambung ke Mac".

## 7. Tampilan dan gerak

- Gaya timbul-cekung Nail dengan cahaya dari kiri atas. Nilai warnanya diambil dari `Sources/NailApp/Theme.swift`, termasuk aksen hijau laut `#2FB3A8`, zaitun untuk selesai, dan merah bata untuk gagal. Tidak ada oren.
- Pindah layar memakai gerakan cair sekitar 0,7 detik, bukan memudar. Tombol membal saat ditekan. Kalau HP mematikan animasi, semua perpindahan langsung terjadi.
- Splash meniru "Banjir coral" yang sudah hijau laut, 3,4 detik. Splash hanya muncul saat app dibuka dari keadaan mati dan bisa dilewati dengan sentuhan **[usulan]**.
- Ikon app memakai huruf N Nail dengan tetes hijau laut.
- Bahasa Indonesia. Target sentuh minimal 48 dp, kontras teks minimal 4.5:1, dan ukuran huruf mengikuti setelan HP. Status selalu memiliki teks atau ikon.

## 8. Susunan app

```
android/
  app/  Kotlin + Jetpack Compose
    layar  ──▶  NailSource (interface)
                  ├─ DemoSource   Tahap A
                  └─ MacSource    Tahap C
.github/workflows/android.yml
```

- Layar hanya mengenal `NailSource`: aliran keadaan (pekerjaan, yang menunggu, obrolan) dan tindakan (jawab izin, setujui, minta revisi, kirim pesan, lanjut, ulangi, mulai pekerjaan).
- Setiap tindakan memiliki hasil: terkirim, gagal, atau sudah dijawab di tempat lain. Kartu baru hilang setelah hasilnya "terkirim".
- `DemoSource` memakai empat pekerjaan contoh yang sama dengan `DemoData.swift` dan bereaksi terhadap tindakan. Misalnya, setelah izin T03 diberikan, ticket itu berjalan lagi. Reaksinya berupa skrip sederhana; mesin alur Mac tidak disalin.
- Contoh di Mac tidak dimulai dengan dokumen yang menunggu persetujuan. `DemoSource` menambah satu, supaya setiap baris di tabel Butuh Anda bisa dicoba sejak app dibuka.
- Data contoh kembali ke awal saat app ditutup. Label "contoh" selalu terlihat di Tahap A.
- Android 10 ke atas **[usulan]**.

**Arah Tahap C, belum untuk dibuat**
- Nail Mac tetap menjadi sumber kebenaran. HP tidak menyimpan antrean keputusan: kalau sambungan putus, tombol dimatikan dan waktu data terakhir ditampilkan.
- Pintu di Mac hanya terbuka di jaringan Tailscale. HP dipasangkan sekali dengan kode QR dan bisa dicabut dari Mac.
- Keputusan pertama yang sampai berlaku, baik dari Mac maupun HP.
- Notifikasi memakai layanan latar Android dengan notifikasi tetap. Pemakaian baterainya harus diukur.

## 9. Build, tanda tangan, dan pemasangan

1. Pekerjaan dilakukan di branch dan worktree terpisah, karena folder utama memiliki perubahan Mac yang belum di-commit. Nama branch tidak diawali `claude/`, supaya build Mac tidak ikut berjalan **[usulan]**.
2. Setelah pemilik mengizinkan push, `android.yml` menjalankan tes, membuat gambar layar, dan membuat APK. Workflow ini hanya berjalan kalau `android/` atau workflow itu sendiri berubah.
3. APK diambil dari halaman Actions. GitHub membungkusnya dalam file zip, jadi file itu dibuka dulu sebelum dipasang. Android akan meminta izin memasang app dari luar Play Store.

**Kunci tanda tangan.** Versi baru hanya bisa menimpa versi lama kalau kuncinya sama. Pemilik membuat kunci sekali di Mac dengan `openssl`, menyimpannya di GitHub Secrets, dan menyimpan cadangannya sendiri. Kunci dan sandinya tidak pernah masuk ke repo atau obrolan. Langkahnya disiapkan pembuat.

## 10. Pengujian

- Tes unit: isi Butuh Anda, reaksi `DemoSource`, saran alur, tindakan yang gagal, dan tindakan yang sudah dijawab.
- Gambar setiap layar dalam mode terang dan gelap dibuat di GitHub tanpa emulator, untuk diperiksa sebelum APK diserahkan.
- Gerakan, bayangan, dan kelancaran hanya bisa dinilai di HP pemilik. Bagian ini tidak dianggap selesai sebelum pemilik mencobanya.

**Tahap A berhasil kalau** pemilik memasang APK tanpa Android Studio, menjawab satu izin, menyetujui satu dokumen, membalas satu obrolan, memulai satu pekerjaan contoh, dan menilai tampilannya terasa seperti Nail.

## 11. Diserahkan ke pembuat

Versi Kotlin, Gradle, dan Compose; cara menggambar bayangan timbul-cekung; alat pembuat gambar layar; pustaka markdown; pembagian file; dan nama paket yang tidak memuat nama pemilik.
