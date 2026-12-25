# Kru agent di layar Pekerjaan

Status: disetujui pemilik pada 25 Desember 2026.

## Tujuan

Pemilik ingin komponen seperti [Agent Crew dari affectUI](https://www.affectui.com/components/agent-crew) ada di Nail, dan membolehkan yang sudah ada diganti.

Tafsiran Claude: pemilik ingin melihat sekilas siapa yang bekerja, siapa yang menunggu siapa, dan kapan hasil satu agent membuka pekerjaan agent berikutnya. Daftar ticket sekarang hanya baris datar.

## Pilihan yang dipertimbangkan

Tempat:

| Tempat | Catatan |
|---|---|
| **Layar Pekerjaan, mengganti daftar ticket** (dipilih pemilik) | Datanya sudah ada di sana dan strukturnya sudah berupa kru. |
| Dashboard | Sudah berisi empat kartu, dan pohonnya butuh lebar. |
| Menu sendiri | Isinya mengulang layar Pekerjaan. |

Susunan:

| Susunan | Catatan |
|---|---|
| A. Pohon menurun | Paling ringkas dan muat di samping Dokumen, tetapi paling tenang. |
| **B. Kru berdampingan** (dipilih pemilik) | Paling jelas siapa yang bekerja bersamaan. Butuh lebar, jadi panel Dokumen tertutup di awal. |
| C. Tetes kru | Paling khas Nail, tetapi teksnya sedikit dan sulit menampung 20 ticket. |

Acuan gambar: `build/pilihan-kru/kru-b.html`. Folder `build` tidak masuk git, jadi dokumen ini yang berlaku kalau keduanya berbeda.

## Yang dibuat

Yang tidak ditandai "dipilih pemilik" adalah keputusan Claude yang bisa dikoreksi.

### Susunan

```
              ┌ Kru Pembayaran QRIS ─── 4 ticket ┐
              │ 2 bekerja, 1 butuh Anda, 1 antre │
              └────────────────┬─────────────────┘
        ┌──────────────────────┼──────────────────────┐
  ┌ T01 Login ────┐    ┌ T02 Bayar ────┐    ┌ T03 Laporan ──┐
  │ Claude        │    │ Claude        │    │ Claude        │
  │ Menjalankan…  │    │ Memeriksa…    │    │ Tiga kali…    │
  │ ● Test   ▰▰▱  │    │ ● Review ▰▰▰  │    │ Butuh Anda  ↻ │
  └───────────────┘    └───────┬───────┘    └───────────────┘
                       ┌ T04 Rekap harian ┐
                       │ Menunggu T02   ◷ │
                       └──────────────────┘
```

- Kartu induk berisi nama pekerjaan, jumlah ticket, dan ringkasan status. Status yang jumlahnya nol tidak ditulis.
- Ticket tanpa ketergantungan berdampingan di bawah kartu induk. Ticket yang menunggu ticket lain menempel di bawah ticket itu.
- Kalau menunggu beberapa ticket, kartunya menempel di bawah ticket yang urutannya paling akhir, dan semua yang belum selesai ditulis di kartunya, misalnya "Menunggu T06 dan T07 selesai".
- Urutannya mengikuti urutan ticket dan tidak berubah saat statusnya berubah. Kartu hanya pindah saat seluruh rantainya selesai.
- Ketergantungan ke ticket yang tidak ada atau yang melingkar dianggap tidak ada, supaya setiap ticket selalu tampil tepat satu kali.

### Lebar

- Paling banyak tiga kolom, dan setiap kolom paling sempit 260 poin dengan jarak 24. Lebar area kru yang menentukan jumlah kolomnya.
- Kalau rantainya lebih banyak dari kolomnya, sisanya turun ke baris baru. Garisnya lewat di sela kolom, tidak menembus kartu.
- Kalau hanya muat satu kolom, susunannya menjadi pohon menurun dengan garis di kiri.
- Satu ticket yang membuka beberapa ticket: anaknya bertumpuk dengan garis di kiri, di dalam kolom yang sama.

### Kartu ticket

| Status | Tampilan |
|---|---|
| Bekerja | Kartu penuh: simbol dan nama agent, kegiatan terakhir, tahap, dan kemajuan tahap. |
| Butuh Anda, kuota habis, dibatalkan | Kartu penuh dengan alasannya. Tombol Ulangi muncul dengan aturan yang sama seperti sekarang. |
| Antre, belum pernah dikerjakan | Kartu dua baris: "Menunggu T02 selesai" atau "Menunggu giliran agent". |
| Antre di antara dua tahap, atau menunggu digabung | Tetap kartu penuh, supaya kartunya tidak mengecil lalu membesar lagi di setiap tahap. |
| Digabung, penerusnya belum selesai | Kartu satu baris bertanda Digabung. |
| Seluruh rantainya selesai | Masuk ke kartu ringkas di bawah, misalnya "7 ticket sudah digabung", yang bisa dibuka. |

- Rantai yang semuanya digabung atau dibatalkan dihitung selesai. Kalau ada yang dibatalkan, jumlahnya ditulis terpisah.
- Kalau semua ticket sudah selesai, kartu ringkasnya langsung terbuka supaya layarnya tidak kosong.
- Kemajuan tahap: satu ruas untuk setiap tahap per ticket di alur pekerjaan itu, misalnya Develop, Test, Review. Kalau hasil Test tidak lulus dan ticket kembali ke Develop, ruasnya ikut mundur.
- Klik kartu, termasuk yang di kartu ringkas, membuka rincian ticket seperti sekarang.
- Agent dibedakan dengan simbol dan nama, bukan warna. Hijau laut hanya untuk yang aktif atau butuh pemilik.

### Panel Dokumen

- Tertutup di awal di semua ukuran jendela (dipilih pemilik). Tombol di kanan atas tetap membukanya, dan kru menyesuaikan jumlah kolomnya.
- Pilihan buka atau tutup berlaku selama layar Pekerjaan terbuka, sama seperti sekarang.

### Gerakan

- **Serah terima:** saat sebuah ticket digabung dan penerusnya mulai dijadwalkan, tetes hijau laut mengalir di garis menuju kartu penerus selama sekitar 0,75 detik. Kartu itu membal, beriak sekali, lalu membesar menjadi kartu penuh saat agentnya mulai.
- Beberapa penerus yang terbuka bersamaan mendapat tetes masing-masing.
- Serah terima yang sudah lewat tidak diputar ulang saat layar dibuka.
- Ruas tahap yang sedang dikerjakan berdenyut pelan, dan berhenti saat Nail di belakang.
- Kartu ikut meleleh saat pindah layar, seperti kartu lain.
- Dengan Reduce Motion, semuanya langsung berpindah.

### Aksesibilitas

- Setiap kartu bisa difokus dengan keyboard, dan tombol Ulangi terpisah dari kartunya.
- Pembaca layar membaca nomor, judul, agent, status, tahap ke berapa, dan ticket yang ditunggu. Garis dan tetesnya dilewati.

## Yang tidak dibuat

- Pemakaian token atau konteks, karena agent di Nail belum melaporkannya. Bar di Agent Crew diganti kemajuan tahap.
- Kirim pesan, jeda, dan hentikan agent dari kartu.
- Pemilih project di kartu induk, karena sudah ada di kolom pekerjaan.
- Kode affectUI. Komponennya berbayar dan untuk React, jadi versi Nail ditulis sendiri dalam SwiftUI.

## Yang tidak berubah

Rel tahap, bar keputusan, kartu izin, layar rincian ticket, dan rencana ticket. Tulisan saat belum ada ticket tetap sama.

## Cara membuatnya

- Penyusunan rantai (siapa di bawah siapa, mana yang diringkas, dan ticket mana yang baru dibuka) menjadi fungsi biasa di `NailCore`, terpisah dari tampilan, supaya bisa diuji.
- Tampilannya satu berkas baru di `Sources/NailApp/Views`, menggantikan `ticketList` di `JobView`. `TicketRow` dihapus karena tidak dipakai di tempat lain.
- Aturan penyimpanan dan mesin pekerjaan tidak diubah.

## Pemeriksaan

- Tes: tanpa ketergantungan, rantai panjang, satu ticket membuka beberapa, menunggu beberapa, ketergantungan melingkar atau tidak ada, rantai selesai, ada yang dibatalkan, dan ticket tambahan dari Coba. Setiap ticket harus tampil tepat satu kali.
- Foto layar terang dan gelap: 4 ticket, 20 ticket, panel Dokumen terbuka, jendela 1000 poin, butuh pemilik, dan semua selesai.
- Serah terima direkam dari jendela yang benar-benar tampil.
