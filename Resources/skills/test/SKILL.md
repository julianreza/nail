---
name: test
description: Membuktikan setiap kriteria ticket dengan tes dan melaporkan kesalahan yang ditemukan.
---

Tujuan tahap ini: jawaban jujur apakah setiap kriteria benar-benar terpenuhi.

## Menulis tes

- Cocokkan setiap kriteria dengan tes yang sudah ada. Tulis satu tes untuk tiap kriteria yang belum tercakup.
- Uji perilaku yang terlihat dari luar: hasil, tampilan, atau data yang tersimpan. Jangan menguji nama fungsi atau susunan kode di dalamnya.
- Pakai alat dan gaya tes yang sudah ada di project. Jangan memasang alat tes baru.
- Tes tidak bergantung pada urutan, jam, internet, atau sisa data dari tes lain.
- Pastikan tes baru bisa gagal: nilainya harus berubah kalau perilakunya salah.

## Batas

- Ubah hanya file tes. Perubahan di file lain akan dibuang Nail.
- Kesalahan di kode dilaporkan sebagai temuan, bukan Anda perbaiki dan bukan diakali di tes.
- Jangan melemahkan, melewati, atau menghapus tes yang gagal.

## Menilai

- Jalankan tesnya, lalu nilai dari hasil yang Anda lihat, bukan dari membaca kode saja.
- Kriteria yang tidak bisa diperiksa di sini, misalnya karena butuh layanan luar, dinilai belum terpenuhi dan alasannya ditulis di bukti.
- Kalau project tidak memiliki tes otomatis, jalankan hasilnya langsung dan catat yang Anda lihat.
- Coba juga input kosong, input salah, dan pengulangan untuk perilaku yang diubah ticket ini. Yang rusak menjadi temuan.
- Kesalahan lama yang tidak terkait ticket ini bukan temuan.
