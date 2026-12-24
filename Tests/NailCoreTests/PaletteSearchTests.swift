import Testing
@testable import NailCore

private let items = [
    PaletteItem(id: "1", title: "Kelap-kelip lampu", subtitle: "Pekerjaan"),
    PaletteItem(id: "2", title: "Laporan bulanan", subtitle: "Ticket T01"),
    PaletteItem(id: "3", title: "Login", subtitle: "Dokumen laporan"),
    PaletteItem(id: "4", title: "Bayar QRIS", subtitle: "Butuh Anda"),
]

private func ids(_ query: String) -> [String] { searchPalette(query, in: items).map(\.id) }

@Test func paletteIgnoresCase() {
    #expect(ids("LOGIN") == ["3"])
    #expect(ids("qris") == ["4"])
}

@Test func wordPrefixBeatsMiddleOfWord() {
    // "lap": awalan judul, lalu awalan subjudul, baru tengah kata.
    #expect(ids("lap") == ["2", "3", "1"])
}

@Test func punctuationStartsAWord() {
    #expect(ids("kelip") == ["1"])
    // Kemunculan pertama di tengah kata, kemunculan berikutnya di awal kata.
    let both = [PaletteItem(id: "a", title: "Kelapa", subtitle: ""),
                PaletteItem(id: "b", title: "Salad lapis", subtitle: "")]
    #expect(searchPalette("la", in: both).map(\.id) == ["b", "a"])
    let repeated = [PaletteItem(id: "a", title: "Kelapa", subtitle: ""),
                    PaletteItem(id: "b", title: "Gelas laci", subtitle: "")]
    #expect(searchPalette("la", in: repeated).map(\.id) == ["b", "a"])
}

@Test func queryMayHaveSeveralWords() {
    #expect(ids("  laporan bul ") == ["2"])
}

@Test(arguments: ["", "   \n"]) func blankQueryKeepsEverythingInOrder(query: String) {
    #expect(ids(query) == ["1", "2", "3", "4"])
}

@Test func noMatchAndNoItemsAreEmpty() {
    #expect(ids("zzz") == [])
    #expect(searchPalette("lap", in: []) == [])
    #expect(searchPalette("", in: []) == [])
    #expect(searchPalette("a", in: [PaletteItem(id: "x", title: "", subtitle: "")]) == [])
}
