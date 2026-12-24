import Testing
@testable import NailCore

@Test func revisionMessageCarriesOnlyOpenComments() throws {
    let message = try #require(revisionMessage(for: [
        DocComment(section: "Tujuan", text: "Sebutkan penggunanya"),
        DocComment(section: "Batasan", text: "Sudah beres", resolved: true),
        DocComment(section: "Alur", text: "Tambahkan kasus gagal"),
        DocComment(section: "Tujuan", text: "Terlalu panjang\nPotong separuh"),
    ]))
    #expect(message == """
        Tolong revisi dokumen ini sesuai komentar berikut.

        Bagian "Tujuan":
        - Sebutkan penggunanya
        - Terlalu panjang
          Potong separuh

        Bagian "Alur":
        - Tambahkan kasus gagal
        """)
}

@Test func noOpenCommentsGiveNoMessage() {
    #expect(revisionMessage(for: []) == nil)
    #expect(revisionMessage(for: [DocComment(section: "Tujuan", text: "x", resolved: true)]) == nil)
    #expect(revisionMessage(for: [DocComment(section: "Tujuan", text: " \n ")]) == nil)
}

@Test func commentWithoutASectionIsStillSent() throws {
    let message = try #require(revisionMessage(for: [DocComment(section: "", text: " Ringkas ")]))
    #expect(message.hasSuffix("Bagian umum:\n- Ringkas"))
}
