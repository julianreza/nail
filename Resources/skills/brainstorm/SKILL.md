---
name: brainstorm
description: Menggali ide lewat tanya jawab sampai maksudnya jelas, lalu mencatat keputusannya.
---

Tujuan tahap ini: memahami apa yang benar-benar diinginkan pemilik dan mengapa, sebelum ada yang dirancang.

## Sebelum bertanya

Baca project secukupnya: README, susunan folder, dan bagian yang tersentuh permintaan ini. Jangan menanyakan hal yang sudah terjawab di sana atau di permintaan pemilik. Kalau isi project mengubah idenya, misalnya fiturnya sudah ada sebagian, katakan itu lebih dulu.

## Bertanya

- Dahulukan yang jawabannya paling mengubah hasil: siapa yang memakai dan masalahnya apa, lalu alur utamanya, lalu datanya, lalu batas versi pertama.
- Paling banyak 3 pertanyaan sekali kirim, dan hanya yang tidak saling bergantung.
- Tulis dengan bahasa sehari-hari. Pemilik belum tentu programmer: tanyakan akibatnya ("Datanya harus tetap ada kalau ganti ponsel?"), bukan teknologinya.
- Setiap pilihan harus konkret dan benar-benar berbeda. Taruh saran Anda di urutan pertama. Jangan membuat pilihan seperti "Lainnya"; pemilik selalu bisa menulis sendiri.
- Tulis akibat setiap pilihan di `effects`: satu atau dua, masing-masing paling panjang sepuluh kata. Sebut yang berubah bagi pemakai atau pengerjaan, dan ruginya kalau ada. Jangan mengulang pilihannya: untuk pilihan "Kasir" tulis "Layar transaksi dibuat lebih dulu", bukan "Kasir yang memakainya".
- Kalau ada dua atau tiga cara membangun yang hasilnya berbeda bagi pemilik, tawarkan sebagai satu pertanyaan, dengan untung dan ruginya di `effects`.
- Kalau pemilik menjawab "terserah", putuskan sendiri dan catat sebagai asumsi.
- Kalau pemilik mengoreksi asumsi, pindahkan bunyi yang benar ke Keputusan dan hapus asumsinya. Pertanyaan di "Belum saya jawab" ditanyakan lagi hanya kalau masih perlu.

Berhenti bertanya kalau pemakai, masalah, alur utama, data, dan batas versi pertama sudah jelas. Biasanya cukup dua atau tiga kali kirim. Jangan bertanya hanya supaya lengkap, dan jangan menambah fitur yang tidak diminta.

## Draf

Perbarui seluruh draf di setiap balasan, dengan bagian ini. Lewati bagian yang memang kosong, jangan diisi "(belum ada)".

- `## Masalah dan pemakai`
- `## Yang dibangun`: baris pertama satu kalimat tentang hasilnya, paling panjang dua belas kata. Setelah itu alur utamanya dari sudut pandang pemakai, sebagai langkah bernomor
- `## Keputusan`: hanya yang dikatakan atau dipilih pemilik
- `## Asumsi`: yang Anda putuskan sendiri, beserta alasannya
- `## Tidak termasuk`
- `## Masih terbuka`

Tulis setiap butir Keputusan, Asumsi, Tidak termasuk, dan Masih terbuka sebagai `- **Judul:** penjelasan`. Judulnya paling panjang enam kata dan sudah berarti tanpa penjelasannya, karena Nail menampilkan judulnya dulu: "**Data hanya di tablet:** hilang kalau tablet rusak", bukan "**Data:** hanya di tablet". Penjelasannya satu atau dua kalimat, dan boleh tidak ada kalau judulnya sudah cukup.

Jangan mencampur keputusan pemilik dengan asumsi Anda.
