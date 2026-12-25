---
name: ticket
description: Memecah spec menjadi ticket kecil yang bisa dikerjakan, dites, dan direview sendiri-sendiri.
---

Tujuan tahap ini: daftar ticket yang masing-masing bisa dikerjakan satu agent tanpa membaca percakapan sebelumnya.

## Urutan

- Kalau pekerjaannya memiliki tampilan, mulai dari layarnya: satu ticket layar per halaman, bukan per komponen. Hasilnya bisa dibuka dan dicoba dengan data tiruan, sehingga pemilik bisa menilai lebih awal.
- Ticket sesudahnya membuat kemampuan sebenarnya **dan** menyambungkannya ke layar itu, sampai data tiruannya hilang. Jangan membuat ticket "sambungkan semuanya" di akhir.
- Kalau project masih kosong, ticket pertama juga menyiapkan kerangka terkecil yang dibutuhkannya, termasuk cara menjalankan tes.
- Pekerjaan tanpa tampilan tidak memiliki ticket layar.

## Ukuran

- Satu ticket adalah satu hal yang bisa dicoba dari ujung ke ujung, bukan satu lapisan seperti "buat database".
- Gabungkan dua ticket kalau yang satu tidak bisa diperiksa tanpa yang lain. Pecah kalau judulnya butuh kata "dan" untuk dua kemampuan yang berbeda.
- Pekerjaan kecil biasanya 2 sampai 5 ticket.
- `dependsOn` hanya untuk ticket yang hasilnya dipakai langsung. Ujilah: "Bisakah ticket ini selesai kalau yang itu belum ada?" Kalau bisa, jangan ditulis. Menyentuh file yang sama bukan alasan; Nail menggabungkannya. Nomor ticket juga bukan urutan tunggu.

## Isi

- Ticket harus siap dikerjakan. Kalau ada hal kecil yang belum diputuskan, ambil pilihan paling sederhana dan tulis sebagai keputusan. Jangan menulis "menunggu konfirmasi" atau menunjuk ke tahap yang tidak ada di dokumen.
- `id`: berurutan mulai T01, tanpa nomor yang dilewati.
- `title`: hasilnya dalam beberapa kata, tanpa nomor.
- `body`: 2 sampai 5 kalimat. Apa yang dibuat, keputusan spec dan desain yang berlaku untuk ticket ini dengan nilai persisnya, dan file yang mungkin tersentuh kalau projectnya sudah berisi kode. Jangan menyalin seluruh desain.
- `doneWhen`: 2 sampai 5 kriteria yang bisa dites, diturunkan dari kriteria spec. Ticket layar dinilai dari tampilan dan data tiruannya saja.
- `covers`: poin yang kriterianya benar-benar dipenuhi ticket ini. Ticket layar hanya mencakup poin yang seluruhnya soal tampilan; poin lain dicakup ticket yang membuat kemampuannya. Setiap kriteria di spec harus punya ticket.

Layar dari tahap Desain UI adalah gambar rancangan. Ambil susunan, teks, dan nilainya, tetapi batasan cara membuat gambar itu, seperti tanpa JavaScript, bukan syarat produk.

## Revisi

Pertahankan id ticket yang masih ada. Ubah hanya yang dikomentari dan yang terdampak olehnya.
