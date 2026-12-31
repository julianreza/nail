# Judul Piksel Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: superpowers:executing-plans. Dikerjakan langsung di satu sesi, tanpa agent per tugas. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Nama pekerjaan dan "Papan ide" memakai huruf piksel Tebal, dan nama yang panjang tetap terbaca utuh dengan font sekarang.

**Architecture:** `PixelFont` di NailCore mengubah teks menjadi daftar titik, atau `nil` kalau teksnya tidak boleh piksel. `PixelText` di NailApp hanya menggambar titik itu. Font sekarang dipakai setiap kali hasilnya `nil` atau tidak muat satu baris.

**Tech Stack:** Swift 6, SwiftUI Canvas, swift-testing. Tanpa pustaka atau berkas font baru.

**Spec:** `docs/superpowers/specs/2026-12-31-judul-piksel-design.md`

## Global Constraints

- Paling banyak 24 huruf termasuk spasi; satu nama tidak pernah mencampur dua gaya.
- Kotak huruf 5 x 7 titik, ditambah 2 baris ke bawah. Setiap titik ditebalkan satu titik ke kanan.
- Titik nama pekerjaan 3 pt, "Papan ide" 2,5 pt, celah 0,5 pt di layar Retina. Warna `Theme.text`.
- Berlaku di semua tahap. Judul ticket, Dashboard, dan teks lain tidak berubah.
- Pembaca layar membaca teks aslinya.
- Dikerjakan di worktree dengan branch `claude/judul-piksel`. Gabung, push, dan pasang menunggu izin pemilik.

## Review Focus

1. Tanda kutip dan tanda hubung yang otomatis diganti macOS (’ “ ” – …) tetap piksel, tidak menjatuhkan nama ke font biasa (Task 1).
2. Nama kosong, hanya spasi, atau berisi baris baru: font biasa, tanpa gambar kosong (Task 1).
3. "é" yang tersusun dari dua kode dan emoji gabungan: seluruh nama font biasa (Task 1).
4. Jendela 1000 pt dengan tombol di kanan: nama 24 huruf beralih ke font biasa kalau tidak muat, tidak menindih tombol (Task 2).
5. Layar luar non-Retina: titik tetap tajam karena ukurannya dibulatkan ke piksel layar (Task 2).

---

## Task 1: Huruf piksel di NailCore

**Files:** Create `Sources/NailCore/PixelFont.swift`, `Tests/NailCoreTests/PixelFontTests.swift`.

**Interfaces — Produces:**

```swift
public struct PixelLayout: Equatable, Sendable {
    public struct Dot: Hashable, Sendable { public let column: Int, row: Int }
    public let columns: Int      // lebar dalam titik, tanpa jarak setelah huruf terakhir
    public let dots: [Dot]       // baris 0...8; garis dasar di bawah baris 6
}
public enum PixelFont {
    public static let rows = 9, baseline = 7, titleLimit = 24
    public static let characters: Set<Character>
    public static func layout(_ text: String) -> PixelLayout?   // nil: ada huruf yang tidak tersedia, atau tidak ada titik
    public static func title(_ text: String) -> PixelLayout?    // layout, tetapi nil di atas titleLimit
}
```

- [ ] **Step 1: Tulis tes yang gagal**

```swift
private let promised = (0x20...0x7E).map { Character(UnicodeScalar($0)!) } + Array("‘’“”–—…")

@Test func everyPromisedCharacterExists() {
    for character in promised { #expect(PixelFont.characters.contains(character), "\(character)") }
}
@Test func everyCharacterLooksDifferent() {
    let shapes = promised.filter { $0 != " " }.map { PixelFont.layout(String($0))! }
    for (index, shape) in shapes.enumerated() { #expect(!shapes[..<index].contains(shape), "\(promised[index + 1])") }
}
@Test func strokesAreTwoDotsWide() {
    let l = PixelFont.layout("L")!
    #expect(l.columns == 6)
    #expect(Set(l.dots.filter { $0.row == 0 }.map(\.column)) == [0, 1])
    #expect(Set(l.dots.filter { $0.row == 6 }.map(\.column)) == [0, 1, 2, 3, 4, 5])
}
@Test func onlyDescendersGoBelowTheBaseline() {
    for character in "gjpqy" { #expect(PixelFont.layout(String(character))!.dots.contains { $0.row >= 7 }) }
    for character in "ABCXYZabcdefhiklmnorstuvwxz0123456789" {
        #expect(PixelFont.layout(String(character))!.dots.allSatisfy { $0.row < 7 }, "\(character)")
    }
}
@Test func lettersAreOneDotApart() {
    #expect(PixelFont.layout("LL")!.columns == 13)
}
@Test func longTitlesStayRegular() {
    #expect(PixelFont.title("Laporan penjualan harian") != nil)      // 24
    #expect(PixelFont.title("Laporan penjualan harian2") == nil)     // 25
}
@Test func unsupportedTextStaysRegular() {
    for text in ["Kasir ☕", "Café", "Cafe\u{301}", "👨‍👩‍👧", "Dua\nbaris", "", "   "] {
        #expect(PixelFont.title(text) == nil, "\(text)")
    }
}
@Test func smartPunctuationIsPixel() {
    #expect(PixelFont.title("Kasir “Bu Ani’s” – v2…") != nil)
}
```

- [ ] **Step 2:** `scripts/test.sh --filter PixelFont`. Gagal: `PixelFont` belum ada.
- [ ] **Step 3: Tulis `PixelFont`.** Tiap huruf ditulis sebagai baris `#` dan `.` dipisah spasi, supaya bentuknya terbaca di kode; baris yang kurang dari 9 berarti kosong. Penebalan dan jarak satu titik dihitung di `layout`, tidak ditulis di tabel. Spasi selebar 3 titik sebelum penebalan. Huruf ini harus persis seperti gambar yang disetujui:

```
A .###. #...# #...# ##### #...# #...# #...#      P ####. #...# #...# ####. #.... #.... #....
L #.... #.... #.... #.... #.... #.... #####      a ..... ..... .###. ....# .#### #...# .####
d ....# ....# .#### #...# #...# #...# .####      e ..... ..... .###. #...# ##### #.... .###.
h #.... #.... ####. #...# #...# #...# #...#      i .#. ... ##. .#. .#. .#. ###
j ...# .... ..## ...# ...# ...# ...# #..# .##.   k #... #... #..# #.#. ##.. #.#. #..#
l ##. .#. .#. .#. .#. .#. ###                    n ..... ..... ####. #...# #...# #...# #...#
o ..... ..... .###. #...# #...# #...# .###.      p ..... ..... ####. #...# #...# #...# ####. #.... #....
r .... .... #.## ##.. #... #... #...             s ..... ..... .#### #.... .###. ....# ####.
u ..... ..... #...# #...# #...# #...# .####
```

  Sisanya digambar dengan gaya yang sama. Yang mudah tertukar dibuat jelas berbeda setelah ditebalkan: `0` dan `O`, `1`, `l`, dan `I`, `5` dan `S`, `8` dan `B`. Huruf yang celahnya tertutup setelah ditebalkan (`M`, `N`, `W`, `m`, `w`, `#`, `%`, `&`, `@`) boleh selebar 7 titik.
- [ ] **Step 4:** Perintah yang sama. Semua lulus.
- [ ] **Step 5:** Commit rancangan, rencana ini, `PixelFont.swift`, dan tesnya: `Add the pixel letters`.

## Task 2: Judul di layar

**Files:** Create `Sources/NailApp/Kit/PixelText.swift`. Modify `Views/JobView.swift` (`jobHeader`), `Views/IdeaSummaryStrip.swift`, `Views/ConversationView.swift` (`boardPanel`), `Snapshots.swift`.

**Interfaces — Consumes:** `PixelFont.layout`, `PixelFont.title`, `PixelLayout`. **Produces:**

```swift
struct PixelText: View { init(_ text: String, layout: PixelLayout, dot: CGFloat, font: Font) }
struct JobTitle: View { init(_ title: String) }
struct IdeaBoardTitle: View { init() }
```

- [ ] **Step 1: Tambah foto** di `jobCases`:
  - `huruf-piksel` (1100 x 420): semua `PixelFont.characters` berurutan, dengan titik 3 pt dan 2,5 pt.
  - `judul-piksel` (1000 x 700): `JobTitle` untuk "Aplikasi kasir", "Laporan penjualan harian", "Laporan penjualan harian untuk pemilik", dan "Kasir ☕", masing-masing di lebar 700 dan 300.
- [ ] **Step 2: Tulis `PixelText`.** `Canvas` dengan satu `Path` berisi semua titik, diisi `Theme.text`. Ukuran titik dibulatkan ke piksel memakai `displayScale`, dan celahnya satu piksel layar. Garis dasarnya disejajarkan dengan `Text("A").font(font).hidden()` di `ZStack(alignment: .leadingFirstTextBaseline)`, supaya tinggi baris sama dengan font biasa. `.accessibilityRepresentation { Text(text) }`.
- [ ] **Step 3: Tulis kedua judul.**
  - `JobTitle`: `ViewThatFits(in: .horizontal)` berisi `PixelText` titik 3 (hanya kalau `PixelFont.title` tidak `nil`), lalu `Text` dengan gaya sekarang: 28 tebal, tracking -0.03, paling banyak 2 baris.
  - `IdeaBoardTitle`: "Papan ide", titik 2,5, font `.nail(16, .bold)`.
- [ ] **Step 4: Pasang** `JobTitle(job.title)` di `jobHeader`, dan `IdeaBoardTitle()` di `IdeaSummaryStrip` dan `boardPanel`. `ticketHeader` tidak disentuh.
- [ ] **Step 5: Foto dan lihat satu per satu**, terang dan gelap:

```bash
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
for n in huruf-piksel judul-piksel pertanyaan brainstorm-bekerja tetes-judul-panjang job; do swift run NailApp --snapshot build/judul-piksel $n; done
```

  Yang harus terlihat: hurufnya sama dengan `terang.png` di folder rancangan; teks di bawah judul tidak bergeser antara nama pendek dan panjang; di `job-sempit` judul tidak menindih tombol; "Papan ide" sejajar dengan tombolnya; tidak ada nama terpotong yang sebelumnya utuh.
- [ ] **Step 6:** `scripts/test.sh`, lalu `swift run NailApp --tree-verify build/judul-piksel`. Keduanya lulus.
- [ ] **Step 7:** Commit: `Set the job title and idea board in pixels`.

## Task 3: Periksa dan serahkan

- [ ] **Step 1:** Satu pemeriksaan menyeluruh atas perubahan di branch terhadap rancangan dan Review Focus; perbaiki temuannya.
- [ ] **Step 2:** Tunjukkan foto terang dan gelap kepada pemilik, lalu minta izin untuk menggabungkan dan memasang.
