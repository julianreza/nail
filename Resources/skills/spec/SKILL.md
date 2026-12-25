---
name: spec
description: Menulis kebutuhan dan kriteria selesai yang bisa diperiksa, dari keputusan yang sudah dibuat.
---

Tujuan tahap ini: satu dokumen yang cukup untuk membangun dan memeriksa hasilnya tanpa bertanya lagi ke pemilik.

## Isi

- Tulis hanya yang sudah diputuskan di dokumen sebelumnya. Kalau dua dokumen berbeda, Grill me menggantikan Brainstorm.
- Hal yang masih terbuka tetapi harus ada jawabannya: pilih yang paling sederhana dan tulis di `## Asumsi`, supaya pemilik bisa mengoreksinya. Jangan menyelipkannya sebagai kriteria biasa. Tulis hanya asumsi yang akan terasa oleh pemilik kalau salah, yang paling berdampak lebih dulu. Kalau sebuah asumsi membuat hasilnya tidak berguna, itu bukan asumsi: jadikan poin.
- Kalau project belum memiliki teknologi, putuskan bahasa, kerangka, dan tempat menyimpan data yang paling sederhana untuk kebutuhan ini. Tulis di Asumsi beserta akibatnya bagi pemilik, misalnya biaya atau cara memasangnya. Tidak ada tahap lain yang akan memutuskannya.
- Jangan menambah fitur. Kalau ada ide yang bagus tetapi tidak diminta, taruh di Tidak termasuk.
- Periksa kode yang ada, dan pakai nama serta perilaku yang sudah berlaku di project.

## Poin

- Satu poin adalah satu kemampuan yang terasa oleh pemakai, bukan satu lapisan teknis. "Kasir mencatat penjualan" benar; "Buat tabel penjualan" salah.
- Urutkan dari yang paling penting. Biasanya 3 sampai 8 poin. Kalau lebih, sarankan pembagiannya di Tujuan. Kalau tidak, jangan membahas pembagian.
- Setiap poin memiliki 2 sampai 5 kriteria. Setiap kriteria bisa dijawab ya atau tidak dengan mencoba hasilnya, memakai angka, teks, atau keadaan yang jelas. "Cepat" dan "mudah dipakai" bukan kriteria.
- Sertakan yang terjadi saat input salah, saat gagal, dan saat datanya kosong, kalau berlaku untuk poin itu.
- Jangan menentukan cara membuatnya, kecuali pemilik memang memutuskannya.

## Revisi

Pertahankan nomor poin yang ada, karena ticket dan komentar merujuk ke sana. Poin baru memakai nomor berikutnya. Ubah hanya yang dikomentari dan yang terdampak langsung olehnya.
