# Pohon keputusan untuk Brainstorm

Status: disetujui pemilik 29 Desember 2026, termasuk untuk Grill me

Gambar yang dipilih pemilik: [terang](2026-12-29-pohon-keputusan/terang.png), [gelap](2026-12-29-pohon-keputusan/gelap.png).

## 1. Maksud

Layar Brainstorm terasa polos: semua kartu sewarna dan sama menonjolnya, dan percakapannya tersembunyi. Pemilik ingin layar yang berwarna dan terasa seperti aplikasi agent yang bagus, lalu memilih "Pohon keputusan" pada 29 Desember 2026.

Pertanyaan agent bercabang ke pilihan jawaban, dan tiap pilihan bercabang ke akibatnya. Pemilik melihat dampak sebuah jawaban sebelum memilihnya.

## 2. Tujuan dan batas

**Tujuan**
1. Pertanyaan yang sedang menunggu menjadi hal pertama yang terlihat.
2. Tiap pilihan menunjukkan akibatnya dalam bahasa sehari-hari.
3. Papan ide dan percakapan tetap bisa dicapai dari layar yang sama.

**Bukan bagian ini**
- Pertanyaan lanjutan di dalam cabang. Pohonnya selalu tiga kolom: pertanyaan, pilihan, akibat.
- Gaya teks dokumen dan balasan agent di layar lain. Itu ditunda pemilik.
- Suara, lampiran, dan aplikasi Android.

**Kegagalan walaupun secara teknis jalan**
- Akibatnya hanya mengulang bunyi pilihannya.
- Teks sulit dibaca karena latar berwarna.
- Latar yang bergerak menghabiskan baterai.

## 3. Pilihan yang dipertimbangkan

**Layar.** Pemilik melihat enam gambar lain (percakapan dan papan, Studio, Fokus, Peta ide, gabungan bergaris, Laguna) sebelum memilih ini. Kekurangan yang diterima: percakapan harus dibuka dulu, dan jendela sempit butuh susunan lain.

**Asal akibatnya** (dipilih: A)

| Cara | Untung | Rugi |
|---|---|---|
| **A. Agent mengirim akibat bersama pertanyaannya** | Langsung terlihat, sekali kirim, bentuknya pasti | Balasan agent sedikit lebih panjang |
| B. Akibat ditulis di dalam teks pilihan | Schema tidak berubah | Mudah rusak, dan jawaban yang dikirim jadi panjang |
| C. Agent ditanya lagi saat pilihan diklik | Hanya dihitung kalau perlu | Menunggu dan memakai kuota setiap klik |

## 4. Layar

### 4.1 Panel pohon

Panel besar berlatar cair hijau laut. Semua teks berada di atas kartu, tidak langsung di atas latar.

- **Pil status**, kiri atas: "Claude menunggu jawaban Anda", atau kegiatan terakhir agent selama bekerja, misalnya "Membaca README.md", beserta lamanya. Datanya sudah ada di log tahap.
- **Penunjuk pertanyaan**, kanan atas: "1 dari 3" dengan tombol sebelumnya dan berikutnya. Hilang kalau pertanyaannya satu.
- **Balasan agent**: satu kartu di samping pil (di bawahnya pada pohon tegak), paling banyak tiga baris, dengan "Selengkapnya". Gambarnya belum memuat ini. Tanpa balasan ini penjelasan agent hanya terlihat kalau percakapan dibuka.
- **Kartu pertanyaan** di kiri: penanda "Perlu Anda", pertanyaannya, dan satu kalimat alasan ditanyakan.
- **Pilihan** di tengah, bernomor: pilihan agent, "Terserah agent", lalu "Tulis sendiri". Pilihan pertama diberi tanda "Saran agent". Paling banyak enam cabang; panelnya meninggi mengikuti isinya.
- **Akibat** di kanan, satu atau dua kalimat per pilihan. Akibat "Terserah agent" ditulis Nail: "Agent memilih dan mencatat alasannya".
- **Tombol utama**, kanan bawah, di ruang kosong sebelah "Tulis sendiri": "Berikutnya", dan "Kirim jawaban" di pertanyaan terakhir. Gambarnya belum memuat ini.

Sebelum ada yang dipilih, semua garis putus-putus. Setelah dipilih, garis ke pilihan dan akibatnya menebal dan mengalir, dan cabang lain meredup. Mengklik pilihan yang sama melepasnya. "Tulis sendiri" berubah menjadi kotak ketik di tempat.

Papan ketik: angka memilih cabang dan Return menekan tombol utama. Keduanya tidak berlaku saat kursor ada di kotak ketik.

### 4.2 Papan ide ringkas

Baris kartu di bawah panel: Yang dibangun, Keputusan Anda, Asumsi agent, dan Masih terbuka. Setiap kartu menampilkan paling banyak dua butir dan jumlahnya. Kartu kosong tidak ditampilkan.

"Lihat semua" membuka papan ide lengkap yang sekarang di tempat yang sama, termasuk Tidak termasuk dan bagian lain. "Koreksi" pada kartu Asumsi membuka papan lengkap itu, supaya jelas asumsi mana yang dikoreksi.

### 4.3 Kotak pesan dan percakapan

Kotak pesan menempel di bawah layar, jadi tetap terlihat saat isinya digulir. Gunanya untuk ide atau pesan bebas. Aturannya tetap: mengirim pesan bebas menutup pertanyaan yang tampil.

"Lihat percakapan" membuka riwayat di panel dari sisi kanan. Pesan Anda berwarna hijau laut; balasan agent berupa teks tanpa gelembung dengan tebal, butir, dan kode yang terformat.

### 4.4 Keadaan

| Keadaan | Yang tampil |
|---|---|
| Agent bekerja | Panel dengan pil kegiatan; pohon memudar dan tidak bisa diklik; kotak pesan tetap bisa diketik |
| Ada pertanyaan | Pohon lengkap |
| Tidak ada pertanyaan lagi | Panel mengecil menjadi balasan agent; papan ide lengkap langsung terbuka; Lanjut menjadi tombol utama |
| Pertanyaan lama tanpa akibat | Kolom akibat hilang dan pilihan melebar |
| Pertanyaan tanpa pilihan | Hanya "Terserah agent" dan "Tulis sendiri" |
| Draf tidak terbaca sebagai papan | Dokumen biasa, seperti sekarang |
| Tahap sudah selesai | Tanpa panel pohon; papan lengkap dan percakapan, hanya dibaca |

Baris "Lanjut" tetap di tempatnya sekarang, di atas panel, karena dipakai semua tahap. Di gambar baris ini tidak terlihat.

### 4.5 Jendela sempit

Kalau lebar isi kurang dari 900 titik, pohon menjadi tegak: pertanyaan di atas, pilihan di bawahnya, dan akibat hanya muncul di dalam pilihan yang dipilih. Kartu papan menjadi dua kolom.

### 4.6 Grill me

Grill me memakai layar percakapan yang sama, jadi ikut memakai pohon ini. Satu pertanyaan dengan "harga" berbeda di tiap pilihan cocok dengan bentuk akibat. Drafnya tetap dokumen, bukan papan.

## 5. Latar dan gerakan

- Latar digambar sendiri dengan `MeshGradient` bawaan macOS: hijau laut, hijau muda, dan sedikit biru. Biru hanya dipakai di latar ini.
- Mengalir pelan, paling banyak 30 gambar per detik. Berhenti saat jendela tidak aktif, saat Reduce Motion menyala, dan saat foto layar.
- Garis yang dipilih mengalir dari pertanyaan ke akibat sekitar 0,4 detik. Ganti pertanyaan memakai lelehan yang sudah ada, bukan memudar.
- Maskot tetap hanya di judul halaman.
- Idenya dari Affect UI (Decision Tree, Lagoon Gradient, Agent Island). Kodenya ditulis sendiri; tidak ada kode mereka yang disalin.

## 6. Data

- `AgentQuestion` mendapat `why` (satu kalimat) dan `effects` (akibat menurut teks pilihannya, paling banyak dua). `options` tetap daftar teks, jadi jawaban yang dikirim ke agent tidak berubah.
- Keduanya boleh tidak ada saat dibaca. Pekerjaan lama tetap terbuka, tanpa menaikkan versi data.
- Schema Claude untuk tahap percakapan: setiap pilihan menjadi objek `text` dan `effects`, dan setiap pertanyaan mendapat `why`.
- Perapian yang ada ikut membuang akibat kosong, akibat yang sama dengan pilihannya, dan akibat dari pilihan yang dibuang.
- Salinan Supabase menyertakan `why` dan `effects` di kolom `items` yang sudah ada. Tidak perlu migrasi.
- Skill brainstorm dan grill mendapat aturan: akibat paling panjang sekitar sepuluh kata, menyebut yang berubah bagi pemakai atau bagi pengerjaan, menyebut ruginya kalau ada, dan tidak mengulang pilihannya.

## 7. Bagian kode yang tersentuh

| Bagian | Perubahan |
|---|---|
| `NailCore/Questions.swift` | `why`, `effects`, dan perapiannya |
| `NailCore/Claude/ClaudeCommand.swift`, `ClaudeReader.swift` | Schema, petunjuk, dan pembacaannya |
| `Resources/skills/brainstorm`, `grill` | Aturan menulis akibat |
| `NailCloud/CloudRows.swift` | Dua isian baru di `items` |
| `Views/QuestionCard.swift` | Diganti tampilan pohon |
| `Views/ConversationView.swift` | Susunan baru dan panel percakapan |
| `Views/IdeaBoardView.swift` | Bentuk ringkas |
| Berkas baru untuk latar cair | Gambar latar dan jedanya |
| Data contoh, `Snapshots.swift` | Akibat contoh dan foto semua keadaan |

## 8. Pemeriksaan

1. Tes: data lama tanpa `why` dan `effects` terbaca; perapian; pembacaan balasan Claude; isi salinan Supabase; bunyi jawaban yang dikirim tidak berubah.
2. Foto terang dan gelap untuk setiap keadaan di 4.4, lebar 1000 dan 1440, serta pertanyaan dan pilihan yang panjang.
3. Kontras teks minimal 4,5 banding 1, termasuk cabang yang meredup.
4. VoiceOver membaca pilihan beserta akibatnya sebagai satu butir, dan seluruh pohon bisa dipakai tanpa tetikus.
5. Rekaman jendela asli untuk gerakannya, dan pemakaian CPU saat diam dibandingkan dengan dashboard.
6. Satu Brainstorm dengan Claude asli untuk menilai mutu akibatnya. Ini memakai kuota, jadi menunggu izin pemilik.

## 9. Diserahkan ke pembuat

Ukuran, jarak, dan bentuk lengkung yang tepat; titik warna latar; dan cara memecah berkas tampilan.
