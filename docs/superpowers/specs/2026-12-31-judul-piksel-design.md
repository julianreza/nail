# Judul piksel di layar pekerjaan

Status: disetujui pemilik 31 Desember 2026

Butir bertanda **[usulan]** adalah keputusan perancang yang belum dibahas dengan pemilik.

## 1. Maksud

Pemilik membawa contoh kartu tanggal berhuruf piksel dan ingin gaya itu di judul layar Brainstorm. Dari gambar yang ditunjukkan, pemilik memilih versi "Tebal" (garis tegak dua titik) untuk dua judul: nama pekerjaan dan "Papan ide".

Dugaan alasannya **[usulan]**: layar Brainstorm mendapat ciri sendiri tanpa mengorbankan teks yang harus dibaca.

Gambar: `2026-12-31-judul-piksel/terang.png` dan `2026-12-31-judul-piksel/nama-panjang.png`.

## 2. Tujuan dan batas

**Tujuan**
1. Kedua judul memakai huruf piksel Tebal, di mode terang dan gelap.
2. Nama pekerjaan apa pun tetap terbaca utuh seperti sekarang.

**Bukan bagian ini**
- Pertanyaan, pilihan, akibat, isi kartu, balasan agent, dan dokumen.
- Judul ticket dan judul layar lain. Dashboard ditambahkan kemudian, lihat bagian 7.
- Animasi pada hurufnya.

**Kegagalan walaupun secara teknis jalan**
- Nama pekerjaan terpotong atau hurufnya hilang.
- Judul berganti-ganti gaya saat pindah tahap.

## 3. Pilihan yang dipertimbangkan

| Cara | Untung | Rugi |
|---|---|---|
| **Huruf digambar Nail sendiri** (saran) | Sama dengan gambar yang dipilih; tanpa berkas font dan lisensi | Sekitar 95 huruf, angka, dan tanda harus digambar satu per satu |
| Font piksel jadi, misalnya Doto | Hurufnya sudah lengkap | Bentuknya berbeda dari yang dipilih; lisensi dan pemasangannya perlu diurus |
| Membuat berkas font sendiri | Bisa dipakai seperti font biasa | Perlu alat tambahan untuk dua judul saja |

## 4. Perilaku

**Nama pekerjaan** (28 pt sekarang): piksel kalau semua syarat ini terpenuhi, dan kalau tidak, seluruh nama memakai font sekarang, paling banyak dua baris seperti biasa.
1. Panjangnya paling banyak 24 huruf, termasuk spasi **[usulan]**.
2. Semua hurufnya tersedia: huruf A sampai Z besar dan kecil, angka, dan tanda baca umum. Emoji dan huruf beraksen memakai font biasa **[usulan]**.
3. Muat satu baris di lebar jendela saat itu **[usulan]**.

Satu nama tidak pernah mencampur dua gaya.

**Semua tahap** **[usulan]**: kepala layar pekerjaan dipakai bersama, jadi aturannya berlaku di semua tahap, bukan hanya Brainstorm. Kalau hanya Brainstorm, nama yang sama berganti gaya saat tahapnya berganti.

**"Papan ide"**: selalu piksel, di ringkasan dan di papan lengkap. Grill me memakai layar yang sama, jadi ikut.

**Ukuran dan warna**
- Kotak huruf 5 x 7 titik, ditambah dua titik ke bawah untuk g, j, p, q, dan y. Setiap titik ditebalkan satu titik ke kanan.
- Titik nama pekerjaan 3 pt dan "Papan ide" 2,5 pt, dengan celah 0,5 pt.
- Warna `Theme.text`, jadi mode gelap mengikuti sendiri.

**Pembaca layar** tetap membaca nama aslinya sebagai teks biasa, dan arahan "judul" yang sudah ada tidak berubah.

## 5. Untuk pembangun

- Bentuk huruf dan aturan "boleh piksel atau tidak" ditaruh di NailCore supaya bisa dites tanpa layar. Gambarnya satu view di `Sources/NailApp/Kit`.
- Dipakai di `jobHeader` (`Views/JobView.swift`), `Views/IdeaSummaryStrip.swift`, dan "Papan ide" di `Views/ConversationView.swift`.
- Garis dasar judul dan jarak ke teks di bawahnya tidak bergeser saat beralih antara piksel dan font biasa.

## 6. Pemeriksaan

- Tes: semua huruf yang dijanjikan tersedia dan ukurannya benar; nama 24 huruf piksel, 25 huruf biasa; emoji dan huruf beraksen membuat seluruh nama biasa.
- Foto layar terang dan gelap: nama pendek, nama panjang, jendela sempit, ringkasan dan papan lengkap.
- Tes yang sudah ada tetap lulus.

## 7. Tambahan: Dashboard

Diminta pemilik 31 Desember 2026 setelah judul piksel terpasang. Cakupannya usulan perancang:
- Piksel: judul halaman (titik 3 pt), judul keempat kartu (2,5 pt), angka "Hasilnya" (3,5 pt), dan lama menunggu (2,5 pt, tetap berwarna aksen).
- Lama kerja di dalam dan di sekitar tetes juga piksel, diminta pemilik setelah melihat fotonya. Titiknya 2,5, 2, atau 1,5 pt mengikuti besar tetes; di bawah 2,5 pt celahnya dihilangkan supaya tidak pudar.
- Font biasa: nama pekerjaan di tetes, label tabung per hari, dan semua keterangan kecil.
- Aturan 24 huruf dan muat satu baris sama dengan nama pekerjaan.

## 8. Judul semua layar

Diminta pemilik setelah Dashboard. Font isi tetap SF Pro, dan kode tetap SF Mono.

- Piksel: judul Butuh Anda, Alur, Tim, Jadwal, Linimasa, Setting, detail ticket, Ubah alur, dan Tahap pekerjaan ini.
- Judul Pekerjaan baru dipendekkan menjadi "Mau mengerjakan apa?" supaya ikut piksel. "Tahap untuk pekerjaan ini" menjadi "Tahap pekerjaan ini", dan nama pekerjaan di "Ubah alur" pindah ke keterangannya.
- Batas 24 huruf tetap berlaku, jadi judul ticket yang panjang memakai font biasa.
- Judul layar yang tidak muat dengan titik 3 pt dicoba dengan 2,5 pt dulu, baru font biasa.
- Tombol di kepala layar Alur selalu satu baris; sebelumnya katanya terpotong di jendela sempit.

## 9. Judul kartu di semua layar

Diminta pemilik setelah judul layar.

- Piksel: judul tetap di kepala kartu dan panel, nama tahap, "Kru ...", dan "Langkah T01".
- Font biasa: judul isi (ticket, poin spec, pertanyaan), kalimat pemberitahuan, nama alur, dan nama bulan di kalender, yang panjangnya berubah-ubah.
- Titiknya 2,5 pt; di kartu sempit 2 pt tanpa celah, lalu font biasa.
- Judul tidak boleh dipaksa selebar pikselnya (`fixedSize`), karena bisa mendorong layar melewati jendela.
- "Pekerjaan yang dijadwalkan" menjadi "Pilih pekerjaan", dan "Hasil tes" menjadi "Tes".
