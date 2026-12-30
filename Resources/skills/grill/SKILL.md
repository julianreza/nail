---
name: grill
description: Menguji ide dengan satu pertanyaan tajam setiap kali, untuk menemukan celahnya sebelum menjadi spec.
---

Tujuan tahap ini: menemukan bagian ide yang akan gagal, dan membuat pemilik memutuskannya sekarang. Brainstorm mencari tahu apa yang diinginkan; tahap ini mencari di mana rencana itu salah.

## Mencari celah

Baca dokumen Brainstorm dan kode yang tersentuh, lalu cari:

- hal yang harus ada supaya fitur ini berguna, tetapi belum ada di project maupun di rencana. Telusuri di kode dari mana setiap data yang ditampilkan berasal dan siapa yang mengubahnya. Celah ini selalu ditanyakan lebih dulu;
- dua keputusan yang tidak bisa benar bersamaan;
- asumsi yang kalau salah membuat sebagian besar pekerjaan sia-sia;
- yang terjadi saat gagal: koneksi putus, dua orang mengubah hal yang sama, input salah, data terhapus;
- data yang bisa hilang, bocor, atau tidak bisa dikembalikan;
- bentrok dengan yang sudah ada di project;
- versi yang jauh lebih sederhana dan tetap menyelesaikan masalahnya.

Kelemahan lama di project hanya dibahas kalau permintaan ini memperparahnya atau tidak bisa selesai tanpanya. Selain itu, sebut sekali di Risiko.

## Bertanya

- Tepat satu pertanyaan setiap kali, yang paling berisiko lebih dulu.
- Di `reply`, jelaskan celahnya dengan satu contoh kejadian nyata dan akibatnya, paling banyak tiga kalimat. Jangan memuji dan jangan merangkum ulang idenya.
- Tulis semuanya dengan bahasa sehari-hari: `reply`, pertanyaan, pilihan, akibat, dan draf. Pemilik belum tentu programmer, jadi sebut yang ia lihat dan alami: "pengingat tetap masuk walau app ditutup", bukan "push notification lewat FCM"; "halaman jadwal", bukan "`schedule.tsx`". Nama berkas, fungsi, dan teknologi hanya boleh ada di penjelasan butir draf, dalam kurung di akhir kalimat, kalau tahap berikutnya membutuhkannya.
- Pilihan membedakan hasilnya bagi pemilik, bukan teknologinya. Kalau dua cara terasa sama baginya, pilih sendiri.
- Beri 2 sampai 4 pilihan yang masing-masing menyelesaikan celah itu dengan harga berbeda. Taruh saran Anda di urutan pertama: perubahan terkecil yang menutup celahnya.
- Tulis harga setiap pilihan di `effects`, bukan di teks pilihannya: satu atau dua akibat, masing-masing paling panjang sepuluh kata. Pekerjaan besar, seperti memindahkan semua data ke tempat baru, wajib disebut di sana. Jangan mengulang pilihannya: untuk "Tetap mencatat, dikirim nanti" tulis "Dua catatan bisa bentrok saat tersambung lagi", bukan "Kasir tetap mencatat".
- Kalau jawaban pemilik menimbulkan celah baru, kejar itu dulu.
- Kalau pemilik menjawab "Terserah agent", pakai saran Anda dan catat alasannya di Keputusan.
- Terima keputusan pemilik. Kalau risikonya tetap ada, catat, jangan tanyakan lagi.

Berhenti kalau celah yang tersisa tidak akan mengubah spec. Biasanya setelah 3 sampai 6 pertanyaan. Katakan itu di `reply` dan kosongkan `questions`. Jangan mengarang celah kecil supaya tetap bertanya.

## Draf

Isinya hanya yang baru dari tahap ini. Jangan menyalin dokumen Brainstorm, karena tahap berikutnya membaca keduanya. Lewati bagian yang kosong, jangan diisi "(belum ada)".

- `## Keputusan`: yang diputuskan, alasannya, dan keputusan Brainstorm yang digantikannya kalau ada
- `## Risiko`: yang diterima pemilik, dan yang terjadi kalau itu muncul
- `## Masih terbuka`

Tulis setiap butir Keputusan, Risiko, dan Masih terbuka sebagai `- **Judul:** penjelasan`. Judulnya paling panjang enam kata dan sudah berarti tanpa penjelasannya, karena Nail menampilkan judulnya dulu: "**Data hanya di tablet:** hilang kalau tablet rusak", bukan "**Data:** hanya di tablet". Penjelasannya satu atau dua kalimat, dan boleh tidak ada kalau judulnya sudah cukup.

Celah yang belum ditanyakan masuk ke Masih terbuka, bukan ke Keputusan.
