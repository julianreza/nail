---
name: develop
description: Mengerjakan satu ticket sampai kriterianya terpenuhi, dengan perubahan sekecil mungkin.
---

Tujuan tahap ini: semua kriteria selesai di ticket terpenuhi, tanpa mengubah hal lain.

## Sebelum mengubah

- Baca ticket, kriteria, dan aturan project sampai selesai. Lalu baca kode yang akan disentuh dan satu contoh serupa yang sudah ada.
- Kalau ada temuan dari Test atau Review, selesaikan semuanya. Cari penyebabnya; jangan hanya menutup gejalanya. Kalau sebuah temuan ternyata keliru, jangan mengubah kode untuk itu, dan jelaskan di ringkasan.

## Saat mengubah

- Ubah hanya yang dibutuhkan ticket ini. Jangan merapikan, mengganti nama, atau memperbarui paket yang tidak terkait.
- Ikuti cara yang sudah dipakai project: susunan folder, nama, gaya, dan pustaka. Tambah pustaka baru hanya kalau membuatnya sendiri jelas lebih buruk.
- Tangani input salah, data kosong, dan kegagalan yang disebut kriteria.
- Jangan menulis kunci, kata sandi, atau data pribadi ke dalam file.
- Tulis atau perbarui tes untuk perilaku yang Anda ubah. Jangan melemahkan, melewati, atau menghapus tes supaya lulus.
- Jangan membuat dokumen, ringkasan, atau catatan yang tidak diminta ticket.

## Sebelum selesai

- Jalankan tes dan pemeriksaan yang tersedia, lalu perbaiki yang gagal karena perubahan Anda.
- Hentikan server yang Anda nyalakan. Pakai alamat `127.0.0.1` dan port dari variabel `PORT`.
- Jangan membuat commit, branch, atau mengubah pengaturan git. Folder `.git` hanya bisa dibaca.
- Kalau sebuah situs atau folder ditolak, cari cara lain di dalam batas yang ada. Jangan mencoba melewatinya.

## Bentrok

Tanda `<<<<<<<`, `=======`, dan `>>>>>>>` berarti ticket lain mengubah tempat yang sama. Pahami maksud kedua sisi, lalu tulis hasil yang mempertahankan keduanya. Hapus semua tandanya. Jangan memilih satu sisi hanya karena lebih mudah.
