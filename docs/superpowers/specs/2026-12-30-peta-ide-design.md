# Peta ide untuk Brainstorm dan Grill me

Status: disetujui pemilik 30 Desember 2026. Grill me ditambahkan atas permintaan pemilik, 30 Desember 2026

Melanjutkan [Pohon keputusan](2026-12-29-pohon-keputusan-design.md). Rancangan ini menggantikan papan ide lengkap yang di sana sengaja dibiarkan.

## 1. Maksud

Pemilik mencoba pohon keputusan pada 30 Desember 2026, lalu menilai papan ide setelahnya kurang menarik: semua kartunya sama, isinya kalimat panjang berjejer, dan warna hilang begitu pertanyaannya habis. Dari tiga gambar, pemilik memilih "Peta ide": idenya di tengah, keputusan dan asumsi bercabang.

Sekali lihat, pemilik tahu apa yang dibangun, mana yang sudah pasti, dan mana yang masih tebakan agent.

Setelah melihat rancangannya, pemilik meminta draf Grill me ikut menjadi peta. Di sana petanya menjawab: apa yang diputuskan setelah diuji, dan risiko apa yang tersisa.

## 2. Tujuan dan batas

**Tujuan**
1. Yang pasti dan yang tebakan terbedakan tanpa membaca kalimatnya.
2. Semua butir punya judul pendek; kalimat lengkapnya satu klik dari sana.
3. Asumsi bisa dikoreksi langsung di cabangnya.

**Bukan bagian ini**
- Mengoreksi risiko atau menjawab yang masih terbuka langsung di cabangnya. Itu tetap lewat kotak pesan.
- Gaya teks dokumen dan balasan agent di layar lain. Itu ditunda pemilik.
- Menyeret, menambah, atau menata ulang cabang. Isi peta selalu berasal dari draf agent.

**Kegagalan walaupun secara teknis jalan**
- Judul pendek menyembunyikan hal penting, atau ada isi draf yang tidak bisa ditemukan di layar.
- Draf besar, seperti pekerjaan POS (8 keputusan, 7 asumsi), menjadi kusut.
- Dua latar bergerak tampil bersamaan.

## 3. Pilihan yang dipertimbangkan

**Layar.** Dipilih pemilik: Peta ide. Yang lain: "Perjalanan pemakai" (alur sebagai jalur bernomor) dan "Periksa satu per satu" (asumsi sebagai tumpukan kartu, tetapi tidak berguna setelah tahapnya selesai).

**Asal judul pendek** (usulan: A)

| Cara | Untung | Rugi |
|---|---|---|
| **A. Pola `**Judul:** penjelasan` di draf** | Agent sudah sering menulis begitu; bentuk data, schema, dan Supabase tidak berubah; dokumennya juga lebih enak dibaca | Agent bisa lupa, jadi perlu cadangan |
| B. Isian baru di schema | Bentuknya pasti | Draf dan isian bisa berbeda isi; menyentuh data, Supabase, dan aplikasi Android |
| C. Memotong kalimat panjang | Tanpa perubahan agent | Judulnya sering terpotong di tengah maksud |

## 4. Layar

```
╭ latar cair ─────────────────────────────────────────────────────╮
│ [● Tidak ada pertanyaan lagi]  [balasan agent]  [percakapan]*   │
│                                                                 │
│ 8 Keputusan Anda                          7 Asumsi agent        │
│ [Dipakai di tablet  ]━━╮               ╭┄┄[Satu lokasi usaha ✎] │
│ [Tunai dan QRIS     ]━━┥ ╭───────────╮ ├┄┄[Butuh internet    ✎] │
│ [Data online        ]━━┿━│ Yang      │┄┤  Tetap mencatat saat   │
│ [Tidak ada struk    ]━━┥ │ dibangun  │ │  offline tidak masuk … │
│ [2 lainnya          ]━━╯ ╰───────────╯ ├┄┄[Tanpa pajak       ✎] │
│                                        │  1 Masih terbuka       │
│                                        ╰┄┄[? Payment gateway  ] │
╰─────────────────────────────────────────────────────────────────╯
 Alur pemakai           Tidak termasuk
 1 Kasir memilih menu   [Banyak cabang] [Kartu debit] [Cetak struk]
```

\* Hanya di tahap yang sudah selesai, yang tidak punya kotak pesan.

### 4.1 Bagian peta

- **Tengah:** "Yang dibangun" dan satu kalimat besar, yaitu baris pertama bagian itu. Di bawahnya masalah dan pemakainya, paling banyak tiga baris; klik untuk membaca semuanya. Tanpa bagian Yang dibangun, isinya masalah. Tanpa keduanya, isinya judul pekerjaan.
- **Kiri, Keputusan Anda:** garis penuh hijau laut dan kartu berbingkai hijau laut, sama dengan cabang terpilih di pohon.
- **Kanan, Asumsi agent:** garis putus-putus dan kartu redup, sama dengan cabang yang belum dipilih.
- **Kanan bawah, Masih terbuka:** seperti asumsi, dengan tanda tanya.
- Setiap kelompok punya judul dan jumlah butirnya. Bedanya terlihat dari garis, bingkai, dan judul, jadi tidak bergantung pada warna saja.
- Kalau hanya satu sisi yang berisi, kartu tengah pindah ke kiri dan cabangnya ke kanan.

Keputusan lebih dari enam dilipat menjadi "2 lainnya", dan klik membukanya. Asumsi dan yang masih terbuka selalu tampil semua, karena itu yang perlu diperiksa pemilik.

### 4.2 Membuka dan mengoreksi

Kartu cabang hanya menampilkan judulnya, paling banyak dua baris. Mengklik kartu membuka kalimat lengkapnya di tempat, dan kartu lain di sisi itu bergeser. Hanya satu yang terbuka. Kartu yang judulnya sudah memuat semuanya tidak bisa diklik.

Selama asumsi masih bisa dikoreksi, setiap asumsi punya tombol pensil "Koreksi". Tombol itu membuka kotak ketik di dalam kartunya, dengan "Kirim koreksi" dan "Batal" seperti sekarang. Teks yang belum dikirim tetap disimpan per asumsi. Aturan dan bunyi pesannya tidak berubah.

### 4.3 Di bawah peta

- **Alur pemakai:** sisa bagian Yang dibangun setelah baris pertamanya, di satu kartu lebar. Langkah bernomor memakai angka di kotak hijau laut. Alur yang punya beberapa bagian, seperti "Alur kasir" dan "Alur pemilik", tetap dengan judulnya.
- **Tidak termasuk:** label kecil yang bisa turun baris. Teksnya tidak dicoret, karena coretan membuat kalimat panjang sulit dibaca. Ini berbeda dari gambar.
- **Bagian lain** dari draf tetap tampil sebagai kartu, supaya tidak ada isi yang hilang.

### 4.4 Peta Grill me

Bentuk dan aturannya sama, dengan isi berikut:

- **Tengah:** kalimat "Yang dibangun" dari dokumen Brainstorm, dengan keterangan "Diuji di Grill me". Kalau dokumen itu tidak ada, isinya judul pekerjaan.
- **Kiri, Keputusan dari pengujian:** garis penuh. Keputusan Brainstorm tidak diulang. Kalau sebuah keputusan menggantikan yang lama, itu disebut di penjelasannya.
- **Kanan, Risiko:** garis putus-putus, dengan tanda segitiga peringatan. Selalu tampil semua, dan tanpa tombol Koreksi.
- **Kanan bawah, Masih terbuka:** sama dengan Brainstorm.

Selama ada pertanyaan, di bawah pohon tampil ringkasan Keputusan, Risiko, dan Masih terbuka dengan "Lihat semua", menggantikan dokumen panjang yang sekarang. Alur pemakai dan Tidak termasuk tidak ada di sini.

### 4.5 Keadaan

| Keadaan | Yang tampil |
|---|---|
| Ada pertanyaan, atau agent bekerja | Pohon keputusan dan ringkasan papan, seperti sekarang. "Lihat semua" membuka peta di bawah pohon, dengan latar diam |
| Tidak ada pertanyaan lagi | Satu panel saja: status dan balasan agent menjadi baris atas peta |
| Tahap sudah selesai | Peta dengan tombol "Lihat percakapan" di kanan atas; tanpa Koreksi |
| Draf lama tanpa judul pendek | Peta tetap tampil dengan judul cadangan (bagian 5) |
| Bagian hanya berisi "(belum ada)" | Dianggap kosong; tidak menjadi cabang |
| Semua bagian kosong | Kartu tengah saja, dengan "Belum ada yang dicatat" |
| Draf hampir kosong, seperti pekerjaan "test" | Judul pekerjaan di tengah, satu keputusan, satu yang terbuka |
| Draf tidak terbaca sebagai papan | Dokumen biasa, seperti sekarang |

### 4.6 Jendela sempit

Kalau lebar isi kurang dari 900 titik, petanya tegak: kartu tengah di atas, lalu Keputusan, Asumsi atau Risiko, dan Masih terbuka di bawahnya, dengan batang di kiri seperti pohon tegak.

### 4.7 Latar dan gerakan

- Latar cair yang sama dengan pohon keputusan, beserta semua aturan jedanya. Hanya satu latar yang bergerak di layar.
- Saat peta pertama kali tampil, garis mengalir dari tengah ke cabang sekitar 0,4 detik. Kartu terbuka dan tertutup dengan gerakan cair yang sudah ada.
- Reduce Motion: langsung tampil, tanpa gerakan.

## 5. Judul pendek

Skill brainstorm dan grill mendapat aturan:
- Setiap butir Keputusan, Asumsi, Risiko, Tidak termasuk, dan Masih terbuka ditulis `- **Judul:** penjelasan`. Judulnya paling panjang enam kata dan sudah berarti tanpa penjelasannya. Penjelasan boleh tidak ada.
- Bagian yang kosong dilewati, tidak diisi "(belum ada)".
- Khusus brainstorm: baris pertama Yang dibangun adalah satu kalimat, paling panjang dua belas kata. Alurnya menyusul sebagai langkah bernomor.

Cara Nail membaca satu butir, berurutan:
1. Diawali teks tebal: itu judulnya, tanpa titik dua, dan sisanya penjelasan.
2. Selain itu, kalimat pertama menjadi judul dan sisanya penjelasan. Titik di dalam angka atau nama berkas, seperti "1.4" dan `README.md`, bukan akhir kalimat.

Judul yang tetap lebih dari dua baris dipotong di layar, dan kartunya bisa dibuka. Koreksi tetap mengutip bunyi asli asumsinya, bukan judulnya.

Tidak ada perubahan pada data tersimpan, schema Claude, atau Supabase.

## 6. Bagian kode yang tersentuh

| Bagian | Perubahan |
|---|---|
| `NailCore/IdeaBoard.swift` | Bagian Risiko dan bagian "(belum ada)"; judul dan penjelasan per butir; baris pertama dan sisa Yang dibangun |
| `Resources/skills/brainstorm`, `grill` | Aturan judul pendek dan bagian kosong |
| `Views/IdeaBoardView.swift` | Diganti tampilan peta |
| `Views/DecisionTreeView.swift` | Garis, simpul, pil status, dan kartu balasan dipisah supaya dipakai bersama; tampilannya tidak berubah |
| `Views/ConversationView.swift` | Peta untuk kedua tahap; satu panel saat pertanyaan habis; tombol percakapan pindah ke peta |
| `Views/IdeaSummaryStrip.swift` | Memakai judul pendek; kartu Risiko |
| `Snapshots.swift`, `TreeCheck.swift`, data contoh | Keadaan baru |

## 7. Pemeriksaan

1. Tes pembacaan: judul tebal, kalimat biasa, titik di tengah angka, butir bersarang, draf besar, dan draf hampir kosong. Contohnya karangan sebesar draf asli; draf pemilik tidak disalin, karena repo ini publik. Setiap teks draf harus muncul di peta atau di bawahnya.
2. Tes bahwa bunyi pesan koreksi tidak berubah.
3. Foto terang dan gelap untuk setiap keadaan di 4.5, untuk Brainstorm dan Grill me, lebar dan sempit, termasuk draf besar dan satu kartu terbuka.
4. Uji tombol dan klik di jendela tersembunyi: buka kartu, koreksi, batal, teks koreksi bertahan setelah pindah layar.
5. Kontras teks minimal 4,5 banding 1. VoiceOver membaca kelompok, judul, lalu penjelasannya.
6. Pemakaian CPU saat diam tidak lebih dari pohon keputusan.
7. Satu Brainstorm dan satu Grill me dengan Claude asli untuk menilai judulnya. Ini memakai kuota, jadi menunggu izin pemilik.

## 8. Diserahkan ke pembuat

Ukuran, jarak, dan lengkung garis; urutan pengerjaan; dan cara memecah berkas tampilan.
