import Testing
@testable import NailCore

private let promised = (0x20...0x7E).map { Character(UnicodeScalar($0)!) } + Array("‘’“”–—…")

@Test func everyPromisedCharacterExists() {
    for character in promised { #expect(PixelFont.characters.contains(character), "\(character)") }
}

@Test func everyCharacterLooksDifferent() {
    var seen: [(Character, PixelLayout)] = []
    for character in promised where character != " " {
        guard let shape = PixelFont.layout(String(character)) else { continue }
        for (other, known) in seen { #expect(known != shape, "\(character) sama dengan \(other)") }
        seen.append((character, shape))
    }
    #expect(seen.count == promised.count - 1)
}

@Test func strokesAreTwoDotsWide() throws {
    let l = try #require(PixelFont.layout("L"))
    #expect(l.columns == 6)
    #expect(Set(l.dots.filter { $0.row == 0 }.map(\.column)) == [0, 1])
    #expect(Set(l.dots.filter { $0.row == 6 }.map(\.column)) == [0, 1, 2, 3, 4, 5])
    #expect(Set(l.dots).count == l.dots.count)
}

@Test func onlyDescendersGoBelowTheBaseline() throws {
    for character in "gjpqy" {
        #expect(try #require(PixelFont.layout(String(character))).dots.contains { $0.row >= 7 }, "\(character)")
    }
    for character in "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefhiklmnorstuvwxz0123456789" {
        #expect(try #require(PixelFont.layout(String(character))).dots.allSatisfy { $0.row < 7 }, "\(character)")
    }
}

@Test func everyDotStaysInsideTheBox() {
    for character in promised {
        guard let layout = PixelFont.layout(String(character)) else { continue }
        #expect(layout.dots.allSatisfy { (0..<layout.columns).contains($0.column) && (0..<PixelFont.rows).contains($0.row) },
                "\(character)")
    }
}

@Test func lettersAreOneDotApart() {
    #expect(PixelFont.layout("LL")?.columns == 13)
}

@Test func longTitlesStayRegular() {
    #expect(PixelFont.title("Laporan penjualan harian") != nil)
    #expect(PixelFont.title("Laporan penjualan harian2") == nil)
}

@Test(arguments: ["Kasir ☕", "Café", "Cafe\u{301}", "👨‍👩‍👧", "Dua\nbaris", "", "   "])
func unsupportedTextStaysRegular(text: String) {
    #expect(PixelFont.title(text) == nil)
}

@Test func smartPunctuationIsPixel() {
    #expect(PixelFont.title("Kasir “Bu Ani’s” – v2…") != nil)
}
