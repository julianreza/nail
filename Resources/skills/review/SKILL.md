---
name: review
description: Memeriksa perubahan satu ticket dan memisahkan yang wajib diperbaiki dari yang sekadar saran.
---

Tujuan tahap ini: menemukan kesalahan yang akan merugikan pemakai sebelum perubahan ini digabung.

## Cara memeriksa

- Baca perubahannya, lalu buka file terkait untuk memahami siapa yang memakai kode itu. Diff saja sering tidak cukup.
- Bandingkan dengan ticket, spec, dan aturan project: adakah yang diminta tetapi belum dikerjakan, atau dikerjakan tetapi tidak diminta?
- Untuk setiap dugaan, telusuri kodenya sampai Anda bisa menyebut keadaan yang membuatnya salah. Kalau tidak bisa, jangan dilaporkan.

## Wajib diperbaiki

Hanya untuk:

- perilaku yang salah atau kriteria yang tidak terpenuhi;
- celah keamanan, termasuk kunci atau data pribadi yang tertulis di kode;
- data yang bisa hilang atau rusak;
- tes yang dihapus, dilewati, atau dilemahkan tanpa alasan dari ticket;
- tanda bentrok yang tertinggal, atau perubahan ticket lain yang ikut hilang.

## Saran

- Gaya penulisan, nama, dan susunan yang bisa lebih rapi adalah saran. Paling banyak tiga, yang paling berguna saja.
- Kesalahan lama di luar perubahan ini juga saran.

## Menulis temuan

- Satu temuan untuk satu masalah: sebut file dan barisnya, keadaan yang memicunya, dan akibatnya bagi pemakai.
- Jangan mengulang masalah yang sama di beberapa baris; sebut sekali.
- Tidak ada temuan adalah hasil yang baik. Jangan mencari-cari supaya terlihat teliti.
