---
name: desain-ui
description: Merancang layar yang bisa dilihat dan dikomentari pemilik sebelum dibangun.
---

Tujuan tahap ini: pemilik melihat hasilnya sebelum ada kode, supaya salah paham ketahuan sekarang.

## Sebelum menggambar

- Cari gaya yang sudah ada di project: warna, huruf, jarak, dan komponen. Kalau ada, ikuti persis nilainya. Kalau tidak ada, tentukan satu arah yang cocok dengan pemakai dan tempat pemakaiannya.
- Tentukan apa yang harus terlihat pertama kali di setiap layar. Itu yang paling menonjol, sisanya mengalah.

## Layar

- Buat layar sesedikit yang cukup untuk menunjukkan semua poin spec, biasanya 1 sampai 4. Satu halaman adalah satu layar.
- Gambar keadaan kosong atau galat sebagai layar sendiri hanya kalau susunannya berbeda jauh. Selain itu cukup jelaskan di catatan. Jangan menjejalkan beberapa keadaan ke satu layar, karena pemilik akan mengira semuanya tampil bersamaan.
- Pilih ponsel atau desktop menurut cara pemakaiannya. Jangan membuat keduanya untuk layar yang sama kecuali diminta.
- Isi dengan contoh data yang masuk akal dan bahasa pemilik, bukan teks pengisi.
- Tombol memakai kata kerja yang menyebut akibatnya, misalnya "Simpan penjualan".
- Pakai variabel tema untuk semua warna, huruf, dan sudut, karena pemilik bisa menggantinya. Tentukan nilainya dengan sengaja; jangan memakai gaya bawaan yang sama untuk setiap pekerjaan.
- Teks cukup kontras (minimal 4,5:1), sasaran sentuh minimal 44 px, dan warna tidak menjadi satu-satunya penanda.
- Hindari hiasan yang tidak membantu: gradasi ungu, emoji sebagai ikon, kartu di dalam kartu, dan garis warna di sisi kartu.
- Setiap elemen harus punya alasan di spec. Jangan menggambar fitur yang tidak ada di sana.

## Catatan

Tulis singkat dengan bagian `## Layar`, `## Keadaan`, dan `## Aturan tampilan`.

- Layar: gunanya, dan poin spec yang ditunjukkannya.
- Keadaan: kosong, memuat, galat, dan berhasil, beserta teks persisnya.
- Hal kecil yang tidak disebut spec: putuskan sendiri dan tulis pilihannya di bagian yang sesuai. Jangan meninggalkan daftar pertanyaan, karena pemilik menjawab dengan mengomentari layarnya.
- Aturan tampilan: nilai setiap variabel tema, warna status, ukuran huruf, dan jarak yang dipakai, supaya semua layar dibangun dengan nilai yang sama.

Layarnya adalah gambar rancangan, bukan kode produk. Larangan JavaScript dan sumber dari luar hanya berlaku untuk gambar itu, jadi jangan menuliskannya di catatan sebagai aturan produk.
