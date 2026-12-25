# Panel Tema di Desain UI

Status: disetujui pemilik dan dibangun.

## Tujuan

Pemilik menentukan warna, huruf, dan gaya desain tanpa menulis kode warna, dan langsung melihat hasilnya di semua layar.

## Pendekatan

| Cara | Kelebihan | Kekurangan |
|---|---|---|
| **A. Nilai tema disimpan sebagai variabel di layar, Nail yang menggantinya (disarankan)** | Langsung terlihat, tanpa kuota, susunan layar pasti tidak berubah | Claude harus menulis layar dengan nama variabel yang sudah ditentukan |
| B. Setiap perubahan tema dikirim ke Claude sebagai revisi | Tidak ada aturan baru untuk layar | Menunggu beberapa menit setiap kali, memakai kuota, dan susunan bisa ikut berubah |
| C. Nail mencari dan mengganti kode warna di HTML | Bisa untuk desain lama | Harus menebak guna setiap warna; satu warna bisa punya dua guna |

## Yang dilihat pemilik

- Kartu **Tema** di kolom kanan Desain UI, di atas Komentar. Di jendela sempit letaknya di bawah kanvas.
- Isinya: tema siap pakai (Asli, Kedai kopi, Modern, Malam), warna utama beserta warna sendiri, latar (Terang, Krem, Gelap), huruf (Bersih, Klasik, Bulat), dan sudut (Tegas, Sedang, Bulat).
- Kanvas berubah seketika. Tidak ada yang disimpan sampai **Pakai tema** ditekan. **Kembalikan** membuang percobaan.
- **Asli** adalah tema buatan Claude, supaya selalu ada jalan kembali.
- **Gaya lain** adalah teks bebas untuk hal yang bukan nilai tema. Isinya dikirim ke Claude sebagai revisi untuk semua layar.

## Aturan

- Layar memakai variabel CSS di `:root`: `--utama`, `--di-atas-utama`, `--utama-teks`, `--latar`, `--permukaan`, `--teks`, `--teks-pelengkap`, `--garis`, `--huruf`, dan `--sudut`. Aturan ini masuk ke instruksi tahap Desain UI.
- Warna status (berhasil, menunggu, gagal) tidak ikut warna utama. Di latar gelap, nilainya harus tetap terbaca.
- Warna teks di atas warna utama dipilih Nail: putih atau hitam, minimal 4,5:1.
- Tema disimpan bersama pekerjaan dan ditulis di `04-desain-ui.md` pada bagian `## Tema`, supaya tahap Ticket memakai nilai yang sama. Kalau catatan Claude menyebut nilai lain, bagian Tema yang berlaku.
- Saat Claude merevisi layar, tema yang dipakai dikirim dan diterapkan lagi ke hasilnya.
- Desain lama tanpa variabel disiapkan Nail sendiri saat pekerjaannya dibuka, tanpa kuota: hanya CSS yang berubah, dan guna setiap warna dibaca dari tempatnya dipakai. Ini menggantikan rencana awal memakai Claude, karena percobaan pada desain tujuh layar belum selesai setelah 25 menit.
- Kalau warna dasarnya tidak bisa dibaca, barulah ada tombol **Siapkan tema** yang meminta Claude melakukannya sekali.
- Kode QR selalu gelap di atas putih dengan pinggiran putih, juga di latar gelap.
- Kalau Desain UI sudah disetujui, tema masih bisa diubah lewat layar tahapnya. Rencana ticket lalu ditandai "perlu ditinjau", seperti saat dokumen lain berubah.

- Tema juga bisa dipilih di jendela Pekerjaan baru, kalau alurnya punya tahap Desain UI, dan boleh dikosongkan. Pilihannya dikirim ke agent bersama permintaan sampai desainnya ada, lalu dipakaikan Nail ke hasilnya.

## Tidak termasuk

- Mengunggah logo, gambar acuan, atau font sendiri.
- Mengubah jarak dan ukuran huruf, karena bisa merusak susunan layar.
- Tema bersama untuk semua pekerjaan. Sementara ini tetap lewat `docs/ai/RULES.md`.

## Pemeriksaan

- Tes: mengganti nilai variabel hanya mengubah `:root`; nilai dari luar tidak bisa menyisipkan CSS; kontras teks di semua tema siap pakai minimal 4,5:1; tema bertahan setelah app dibuka lagi dan setelah revisi.
- Foto: terang, gelap, jendela sempit, dan desain lama tanpa variabel.
- Uji nyata: satu desain baru dari Claude memakai semua variabel yang ditentukan, dan desain POS bisa disiapkan tanpa susunannya berubah.
