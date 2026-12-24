# Sidebar dua kolom dan layar Setting

Status: disetujui pemilik pada 25 Desember 2026.

## Tujuan

Menu Nail sekarang terpencar: Dashboard dan Butuh Anda di atas daftar pekerjaan, sedangkan Alur, Jadwal, dan Linimasa di bawahnya. Pemilik ingin menu yang jelas di kiri dan sebuah menu Setting.

Alasan "terpencar" adalah tafsiran Claude yang sudah disampaikan ke pemilik dan tidak dikoreksi.

## Yang dibuat

### Strip menu (dipilih pemilik)

```
  ╭────╮   Cari             ⌘K
  │ N• │
  │ ▦  │
  │ ♪³ │   nail
  │ Y  │    Pembayaran QRIS
  │ ▤  │    Tombol login mati
  │ ◷  │   toko
  │ ▢  │    Laporan bulanan
  │    │    Aplikasi kasir
  │    │
  │ ⚙  │   + Pekerjaan baru
  ╰────╯
```

- Satu kapsul timbul setinggi jendela di paling kiri, berisi ikon saja. Tombol jendela macOS tetap punya ruang kosong di atasnya.
- Logo Nail di puncak kapsul, di atas Dashboard, tanpa tulisan (dipilih pemilik). Huruf N timbul dengan tetes coral, sama dengan splash dan ikon Dock, tanpa kotak. Logonya hiasan, bukan tombol, dan dilewati pembaca layar.
- Urutan: Dashboard, Butuh Anda, Alur, Jadwal, Linimasa, Dokumen. Setting berada di dasar kapsul.
- Dokumen tetap redup dan tidak bisa ditekan karena layarnya belum ada. Keterangannya "Dokumen, segera".
- Nama menu muncul di kanan ikon saat kursor berada di atasnya atau saat ikon mendapat fokus keyboard. Pembaca layar selalu membaca nama lengkapnya.
- Butuh Anda memakai angka coral di sudut ikon. Angkanya hilang kalau tidak ada yang menunggu.

### Kolom pekerjaan

- Berisi pencarian, daftar pekerjaan per project, dan tombol Pekerjaan baru. Hanya daftarnya yang digulir.
- Selalu terlihat di semua layar, termasuk Setting.
- Lebar strip dan kolom ini bersama sekitar 312 poin, sekarang 294.

### Gerakan

- Satu penanda cekung untuk kedua kolom, jadi penandanya tetap mengalir antar menu dan antara menu dan pekerjaan.
- Layar Setting muncul dengan lelehan yang sama seperti layar lain. Kapsul ikut dalam gerakan pembuka app.
- Dengan Reduce Motion, semuanya berpindah langsung.

### Layar Setting

Dibuka dari ikon Setting, ⌘, dan pencarian cepat. Setiap perubahan langsung berlaku, tanpa tombol Simpan.

| Setelan | Perilaku |
|---|---|
| Agent bersamaan | 1 sampai 8, awalnya 3. Berlaku untuk semua pekerjaan, termasuk pekerjaan contoh. Kalau diturunkan, agent yang sedang bekerja tetap selesai dan yang berikutnya antre. |
| Cegah Mac tidur | Awalnya menyala. Mac ditahan tetap bangun selama ada agent yang bekerja atau ada jadwal. Agent yang berhenti menunggu pemilik tidak menahan Mac. |
| Status agent | Claude "Agent contoh", Codex dan Hermes "Menyusul". Hanya dibaca. |

- Agent bersamaan dan Cegah Mac tidur tersimpan setelah Nail ditutup. Nilai tersimpan yang rusak atau di luar batas kembali ke nilai yang sah.
- Cegah Mac tidur sekarang hanya berlaku untuk pekerjaan dari Jadwal. Cakupannya melebar menjadi semua pekerjaan. Sakelar di layar Jadwal tetap ada dan memakai nilai yang sama.

## Tidak dibuat

- Pilihan tema: terang dan gelap tetap mengikuti macOS.
- Notifikasi, login agent, dan lokasi CLI: menunggu agent sungguhan.
- Strip yang bisa dilipat atau diubah lebarnya.
- Penyimpanan pekerjaan dan alur.

## Batasan

- Memakai komponen, warna, dan gerakan Nail yang sudah ada. Tanpa kaca dan tanpa animasi memudar sebagai pengganti lelehan.
- Semua isi strip muat di jendela terkecil, 1000 x 640.
- Foto layar dan pemeriksaan otomatis tidak membaca atau mengubah setelan pemilik yang tersimpan.

## Pilihan yang dipertimbangkan

**Susunan**
1. Satu kolom dengan menu di atas: semua nama terbaca, tetapi daftar pekerjaan memendek.
2. **Dua kolom (dipilih pemilik):** daftar pekerjaan paling lega dan menu terpisah.
3. Hanya menambah Setting: perubahan terkecil, tetapi menu tetap terpencar.

**Bentuk strip**
1. Ikon saja: paling tipis.
2. **Strip timbul (dipilih pemilik):** paling sesuai dengan gaya timbul-cekung. Nama menu baru terlihat saat kursor di atasnya.
3. Ikon dan nama: paling mudah dibaca, tetapi lebih lebar.

**Tempat logo**
1. **Puncak strip (dipilih pemilik):** selalu terlihat dan tidak mengambil ruang daftar pekerjaan.
2. Di atas kolom pekerjaan dengan tulisan Nail: lebih menonjol, tetapi daftar memendek sekitar 50 poin.
3. Hanya di layar Setting: sidebar tetap tanpa logo.

**Tempat Setting (keputusan Claude)**
1. **Layar di jendela utama:** gerakannya sama dengan layar lain, dan kolom pekerjaan tetap terlihat.
2. Jendela Settings macOS yang terpisah: lazim di Mac, tetapi keluar dari bahasa gerak Nail.

## Selesai kalau

- Setiap ikon membuka layarnya, dan namanya muncul lewat kursor maupun keyboard.
- Setelan tetap sama setelah Nail ditutup dan dibuka lagi.
- Menaikkan batas agent langsung memulai agent yang antre, juga pada pekerjaan contoh.
- Foto layar terang dan gelap diperiksa pada 1440 x 900 dan 1000 x 640, dan gerakannya direkam dari jendela yang benar-benar tampil.
- Tes yang ada dan tes baru untuk setelan lulus.

## Diserahkan ke pelaksana

Ukuran persis ikon dan jarak, susunan file, dan cara menyimpan setelan.
