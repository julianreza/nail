# Tetes, maskot Nail

Status: disetujui pemilik pada 25 Desember 2026.

## Tujuan

Pemilik meminta maskot yang sesuai tema Nail, lalu memilih Tetes: tetes hijau laut dari logo dan dashboard yang diberi wajah dan dua butiran tangan. Setelah melihat contoh geraknya, pemilik meminta Tetes dipasang di tiga tempat: layar kosong, halaman pekerjaan, dan Butuh Anda.

Tafsiran Claude: Tetes membuat Nail terasa hidup dan menunjukkan keadaan pekerjaan sekilas, tanpa harus membaca status.

Acuan gerak: `build/maskot/tetes.mp4`. Folder `build` tidak masuk git, jadi dokumen ini yang berlaku kalau keduanya berbeda.

Yang tidak ditandai "dipilih pemilik" adalah keputusan Claude yang bisa dikoreksi.

## Pilihan yang dipertimbangkan

| Cara | Catatan |
|---|---|
| **Digambar langsung dengan kode cair Nail** (dipilih) | Warna, bayangan, dan mode gelap ikut Nail. Bisa berganti ekspresi kapan saja tanpa terputus. |
| Memutar video | Mudah dipasang, tetapi latarnya tidak menyatu dan pergantian ekspresinya melompat. |
| Satu Tetes yang selalu melayang di jendela | Paling hidup, tetapi menutupi isi dan mengganggu saat bekerja. |

## Yang dibuat

### Suasana

| Suasana | Gerak |
|---|---|
| Diam | Bernapas, ujungnya bergoyang, sesekali berkedip dan melirik |
| Bekerja | Mengoper kartu dari tangan ke tangan |
| Butuh Anda | Memanjang, melompat kecil, melambai |
| Selesai | Melompat gembira, butirannya terpercik |
| Gagal | Meleleh jadi genangan yang sedih |

Ekspresi berganti di balik kedipan. Lompatan dan lambaian hanya sekitar 4,5 detik, lalu Tetes tenang dengan wajah yang sama, supaya tidak mengganggu saat pemilik membaca.

### 1. Layar kosong

Tetes menggantikan ikon bulat. Tulisan dan tombolnya tetap.

| Layar | Suasana | Ukuran |
|---|---|---|
| Belum ada pekerjaan | Jatuh lalu bangkit, kemudian diam | 160 |
| Dashboard, belum ada yang dikerjakan | Diam | 112 |
| Linimasa, belum ada yang berjalan | Diam | 112 |
| Butuh Anda, tidak ada yang menunggu | Selesai, kemudian diam | 112 |

Layar kosong kecil yang berisi petunjuk, seperti "Pilih tahap" dan "Tulis pekerjaan dulu", tetap memakai ikon.

### 2. Halaman pekerjaan

```
   ◖Tetes◗   Pembayaran QRIS                    [Ubah alur] [≡]
     72      Alur Fitur, 2 ticket berjalan
   ──●────●────○────○──  rel tahap
```

Tetes berdiri di kiri judul pekerjaan. Kalau beberapa keadaan terjadi bersamaan, yang paling atas di tabel ini yang dipakai:

| Keadaan pekerjaan | Suasana |
|---|---|
| Ada tahap yang gagal | Gagal |
| Ada yang butuh keputusan Anda, termasuk siap digabung | Butuh Anda |
| Ada agent yang bekerja | Bekerja |
| Pekerjaan selesai | Selesai, kemudian diam |
| Belum dimulai, antre, atau menunggu kuota | Diam |

"Butuh keputusan Anda" memakai aturan yang sama dengan layar Butuh Anda, jadi keduanya tidak pernah berbeda. Rincian ticket tidak memakai Tetes.

### 3. Butuh Anda

Tetes ukuran 72 di kiri judul layar. Ia melambai saat layar dibuka dan setiap kali ada keputusan baru. Kalau tidak ada yang menunggu, ia pindah ke layar kosongnya.

### Aturan bersama

- Paling banyak satu Tetes di satu layar. Kalau dua kartu dashboard sama-sama kosong, hanya kartu "Ke mana waktunya" yang memakainya.
- Tidak pernah lebih kecil dari 56 poin, karena kartu yang dioper tidak terbaca di bawah itu.
- Berhenti bergerak saat Nail di belakang. Dengan Reduce Motion, Tetes diam dengan ekspresi yang sesuai.
- Bukan tombol, dan dilewati pembaca layar karena keadaannya sudah tertulis di layar.

## Yang tidak berubah

Logo, splash, ikon Dock, tetes waktu di dashboard, menu di kiri, rel tahap, dan kru agent. Tidak ada suara, balon kata, atau setelan untuk mematikan Tetes.

## Cara membuatnya

- Contoh geraknya dirapikan menjadi komponen di `Sources/NailApp/Kit`, memakai `Drops.draw` yang sudah ada.
- Aturan suasana pekerjaan menjadi fungsi biasa di `NailCore`, supaya bisa diuji.
- `EmptyState` mendapat pilihan memakai Tetes; pemakai lain tidak berubah.
- **Urutan dengan kru agent:** pekerjaan itu sedang mengubah `JobView`, `RootView`, dan `Snapshots`. Komponen dan aturannya dibuat dulu di berkas baru. Berkas bersama baru disentuh setelah kru agent selesai.

## Pemeriksaan

- Tes setiap baris tabel keadaan pekerjaan, termasuk saat beberapa terjadi bersamaan.
- Foto layar terang dan gelap untuk ketiga tempat, juga di jendela 1000 poin dengan judul panjang.
- Pergantian suasana direkam dari jendela yang benar-benar tampil, sekaligus memeriksa bahwa gerakannya berhenti saat Nail di belakang.
