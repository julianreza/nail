import Testing
@testable import NailCore

@Test func draftIsReadIntoABoard() throws {
    let board = try #require(IdeaBoard("""
    # Brainstorm

    ## Masalah dan pemakai
    Rekap harian sering salah.

    ## Yang dibangun
    1. Kasir membuat QRIS.

    ## Keputusan
    - QRIS per transaksi
      - termasuk pesan antar
    * Rekap otomatis
      dari transaksi

    ## Asumsi:
    1. Satu toko, karena hanya satu yang disebut
    Tanpa cabang

    ## **Tidak termasuk**
    - Stok

    ## Masih terbuka
    - Data lama?

    ## Biaya
    Gratis.
    """))
    #expect(board.problem == "Rekap harian sering salah.")
    #expect(board.build == "1. Kasir membuat QRIS.")
    #expect(board.decisions == ["QRIS per transaksi\n- termasuk pesan antar", "Rekap otomatis\ndari transaksi"])
    #expect(board.assumptions == ["Satu toko, karena hanya satu yang disebut", "Tanpa cabang"])
    #expect(board.excluded == ["Stok"])
    #expect(board.open == ["Data lama?"])
    #expect(board.others == [.init(title: "Biaya", text: "Gratis.")])
}

@Test func unknownPartsOfTheDraftAreKept() throws {
    let board = try #require(IdeaBoard("Pengantar.\n## Masalah\nSalah hitung.\n### Contoh\nHari Senin.\n## Arah\n- QRIS\n## Asumsi\n### Data\n- Satu toko"))
    #expect(board.problem == "Salah hitung.\n### Contoh\nHari Senin.")
    #expect(board.assumptions == ["### Data", "Satu toko"])
    #expect(board.others == [.init(title: "", text: "Pengantar."), .init(title: "Arah", text: "- QRIS")])
}

@Test func otherDraftsStayDocuments() {
    #expect(IdeaBoard("") == nil)
    #expect(IdeaBoard("# Brainstorm") == nil)
    #expect(IdeaBoard("# Brainstorm\n## Arah\n- QRIS") == nil)
    #expect(IdeaBoard("# Brainstorm\n## Keputusan\n") == nil)
}

@Test func correctionCarriesAnswersAndOpenQuestions() {
    let questions = [AgentQuestion("Siapa?", options: ["Kasir"]), AgentQuestion("Dari mana?", options: [])]
    #expect(correctionReply(to: "Satu toko\n- tanpa cabang", correction: " Dua toko ", questions: questions, answers: [0: .option("Kasir")])
            == "Koreksi asumsi \"Satu toko\": Dua toko\n\nSiapa?\nKasir\n\nBelum saya jawab:\n- Dari mana?")
    #expect(correctionReply(to: "Satu toko", correction: "Dua toko", questions: [], answers: [:])
            == "Koreksi asumsi \"Satu toko\": Dua toko")
    #expect(correctionReply(to: "Satu toko", correction: " \n", questions: questions, answers: [0: .option("Kasir")]) == nil)
}

@MainActor @Test func sampleCorrectionsBecomeDecisions() async throws {
    let job = Job(project: "toko", title: "Kasir", request: "Kasir", workflow: Workflow.builtIns[0])
    let runner = JobRunner(job: job, adapters: DemoData.adapters(speed: 0), slots: AgentSlots(), operations: FakeOperations())
    runner.send(.start)
    await runner.waitUntilIdle()
    let first = try #require(IdeaBoard(runner.drafts["brainstorm"] ?? ""))
    #expect(first.assumptions.count == 2 && !first.decisions.isEmpty)
    for (assumption, text) in zip(first.assumptions, ["Dua toko", "Pukul 22.00"]) {
        let reply = try #require(correctionReply(to: assumption, correction: text, questions: [], answers: [:]))
        #expect(runner.say(reply, stageID: "brainstorm"))
        await runner.waitUntilIdle()
    }
    let last = try #require(IdeaBoard(runner.drafts["brainstorm"] ?? ""))
    #expect(last.decisions == first.decisions + ["Dua toko", "Pukul 22.00"])
    #expect(last.assumptions.isEmpty)
}

@Test func summaryShowsTwoItemsAndTheCount() throws {
    let board = try #require(IdeaBoard("## Masih terbuka\n- D\n## Asumsi\n- X\n## Keputusan\n- **A:** alasan\n- B\n- C\n## Yang dibangun\nKasir. Lalu pemilik."))
    #expect(board.summary == [
        .init(kind: .build, items: ["Kasir"], total: 1), .init(kind: .decisions, items: ["A", "B"], total: 3),
        .init(kind: .assumptions, items: ["X"], total: 1), .init(kind: .open, items: ["D"], total: 1),
    ])
}

@Test func emptyCardsAreLeftOut() throws {
    let board = try #require(IdeaBoard("## Masalah\nRekap salah\n## Keputusan\n- A"))
    #expect(board.summary.map(\.kind) == [.decisions])
}

@Test(arguments: [
    ("**Satu toko:** pemilik tidak menyebut cabang.", "Satu toko", "pemilik tidak menyebut cabang."),
    ("**Satu toko**: tanpa cabang", "Satu toko", "tanpa cabang"),
    ("**Tagihan disimpan di server.** Kasir menekan \"Cek status\".", "Tagihan disimpan di server", "Kasir menekan \"Cek status\"."),
    ("**Gateway yang dipakai** (dari Brainstorm): diputuskan nanti", "Gateway yang dipakai", "(dari Brainstorm): diputuskan nanti"),
    ("**Tanpa struk**", "Tanpa struk", nil),
    // Tebal di awal kalimat biasa bukan judul.
    ("**Kasir** memakai tablet. Pemilik memakai ponsel.", "**Kasir** memakai tablet", "Pemilik memakai ponsel."),
    ("Data disimpan di browser. Akibatnya, data bisa hilang.", "Data disimpan di browser", "Akibatnya, data bisa hilang."),
    ("Versi 1.4 membaca `README.md` dulu", "Versi 1.4 membaca `README.md` dulu", nil),
    ("Database online, mis. Firebase. Perlu akun.", "Database online, mis. Firebase", "Perlu akun."),
    ("Teks kosong ditolak, atau tetap ditambahkan? Belum diputuskan.", "Teks kosong ditolak, atau tetap ditambahkan?", "Belum diputuskan."),
    ("Jalankan `a. B` dulu", "Jalankan `a. B` dulu", nil),
    ("QRIS per transaksi\n- termasuk pesan antar", "QRIS per transaksi", "- termasuk pesan antar"),
    ("**:** kosong", "**:** kosong", nil),
] as [(String, String, String?)])
func pointHasAShortTitle(text: String, title: String, detail: String?) {
    let point = IdeaBoard.Point(text)
    #expect(point.title == title)
    #expect(point.detail == detail)
    #expect(point.text == text)
}

@Test func grillDraftIsABoardWithRisks() throws {
    let board = try #require(IdeaBoard("# Grill me\n## Keputusan\n- (belum ada)\n## Risiko\n- **PIN bocor:** bisa diganti.\n## Masih terbuka\n_(belum ada)_"))
    #expect(board.risks == ["**PIN bocor:** bisa diganti."])
    #expect(board.decisions.isEmpty && board.open.isEmpty && board.others.isEmpty)
    #expect(board.summary == [.init(kind: .risks, items: ["PIN bocor"], total: 1)])
}

@Test func emptySectionsStillMakeABoard() throws {
    let board = try #require(IdeaBoard("## Keputusan\n_(belum ada keputusan baru dari tahap ini)_\n## Risiko\n- (Belum ada)"))
    #expect(board.decisions.isEmpty && board.risks.isEmpty)
    // Kalimat biasa bukan penanda kosong.
    #expect(IdeaBoard("## Risiko\n- Belum ada cadangan data.")?.risks == ["Belum ada cadangan data."])
}

@Test(arguments: [
    ("Kasir mencatat penjualan. Datanya online.\n1. Pilih menu", "Kasir mencatat penjualan", "Datanya online.\n1. Pilih menu"),
    ("**Aplikasi kasir untuk satu kafe.**\n\n**Alur kasir**\n1. Pilih menu", "Aplikasi kasir untuk satu kafe", "**Alur kasir**\n1. Pilih menu"),
    ("1. Kasir membuat QRIS.", nil, "1. Kasir membuat QRIS."),
    ("**Alur kasir**\n1. Pilih menu", nil, "**Alur kasir**\n1. Pilih menu"),
    ("### Alur\n- Pilih menu", nil, "### Alur\n- Pilih menu"),
    ("Kasir mencatat penjualan.", "Kasir mencatat penjualan", ""),
] as [(String, String?, String)])
func buildSplitsIntoIdeaAndFlow(text: String, idea: String?, flow: String) throws {
    let board = try #require(IdeaBoard("## Yang dibangun\n\(text)"))
    #expect(board.idea == idea)
    #expect(board.flow == flow)
}
