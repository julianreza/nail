import AppKit
import NailCore
import SwiftUI

/// Brainstorm dan Grill me dengan Claude asli dan model bawaan pemilik, dua giliran masing-masing:
/// `--tree-live <folder project> <folder hasil>`. Hasil yang sudah ada hanya difoto ulang, tanpa kuota.
@MainActor
enum TreeLive {
    private struct Turn: Codable { let reply, draft: String; let questions: [AgentQuestion]; let seconds: Double }

    private static let request = "App pencatat penjualan untuk toko kecil. Kasir mencatat barang yang terjual, pemilik melihat hasilnya."
    private static let brainstorm = """
        ## Masalah dan pemakai
        Penjualan toko kelontong masih di buku tulis, jadi totalnya sering salah. Dua kasir bergantian pagi dan malam, pemilik memantau dari rumah.
        ## Yang dibangun
        Kasir memilih barang dan jumlahnya, lalu menyimpan penjualan. Pemilik membuka total hari ini dari ponselnya.
        ## Keputusan
        - Kasir memakai tablet di toko, pemilik memakai ponsel
        - Pemilik melihat total hari ini kapan saja
        - Tanpa pembayaran online
        ## Asumsi
        - Data tetap disimpan di tablet seperti sekarang, supaya cepat selesai
        ## Tidak termasuk
        Stok dan laporan bulanan.
        """

    static func run(project: URL, output: URL) async -> Int32 {
        try? FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        let adapter = ClaudeAdapter(directory: project, locate: { await ClaudeAdapter.locate() }, skill: { AppModel.skills.text($0) })
        async let first = talk(adapter, "brainstorm", [:], output)
        async let second = talk(adapter, "grill", ["brainstorm": brainstorm], output)
        let passed = await [first, second]
        return passed.allSatisfy(\.self) ? 0 : 1
    }

    private static func talk(_ adapter: ClaudeAdapter, _ stageID: String, _ documents: [String: String], _ output: URL) async -> Bool {
        let file = output.appending(path: "\(stageID).json")
        var turns = (try? JSONDecoder().decode([Turn].self, from: Data(contentsOf: file))) ?? []
        if turns.isEmpty {
            guard let stage = Workflow.builtIns[0].stage(stageID) else { return false }
            var session: String?, message: String?
            for _ in 0..<2 {
                let start = Date()
                var result: AgentResult?
                for await event in adapter.run(AgentRequest(jobID: UUID(), stage: stage, request: request, documents: documents,
                                                            sessionID: session, message: message)) {
                    switch event {
                    case .finished(let value): result = value
                    case .session(let id): session = id
                    case .failed(let failure): print("GAGAL \(stageID): \(failure)")
                    default: break
                    }
                }
                guard case .conversation(let reply, let draft, let questions)? = result else { return false }
                turns.append(Turn(reply: reply, draft: draft, questions: questions, seconds: Date().timeIntervalSince(start)))
                try? JSONEncoder().encode(turns).write(to: file)
                message = questionReply(questions, answers: Dictionary(uniqueKeysWithValues: questions.enumerated().compactMap { index, question in
                    question.options.first.map { (index, .option($0)) }
                }))
                if message == nil { break }
            }
        }
        var mapped = true
        for (number, turn) in turns.enumerated() {
            print("\n=== \(stageID) giliran \(number + 1), \(Int(turn.seconds)) dtk\n\(turn.reply)")
            for (index, question) in turn.questions.enumerated() {
                print("\n? \(question.text)\n  mengapa: \(question.why ?? "-")")
                for option in question.options {
                    print("  * \(option)")
                    for effect in question.effects[option] ?? [] { print("      -> \(effect) (\(effect.split(separator: " ").count) kata)") }
                }
                await photograph(turn, index, output.appending(path: "\(stageID)-\(number + 1)-\(index + 1).png"))
            }
            guard let board = IdeaBoard(turn.draft) else { print("GAGAL \(stageID): draf tidak terbaca sebagai peta"); mapped = false; continue }
            print("\n--- draf\n\(turn.draft)\n--- ide: \(board.idea ?? "(tidak ada)")")
            for (name, items) in [("keputusan", board.decisions), ("asumsi", board.assumptions), ("risiko", board.risks),
                                  ("tidak termasuk", board.excluded), ("terbuka", board.open)] {
                for point in items.map(IdeaBoard.Point.init) { print("[\(name)] \(point.title.split(separator: " ").count) kata: \(point.title)") }
            }
            let center = documents["brainstorm"].map { IdeaMapView.Center(board: IdeaBoard($0), jobTitle: "Uji", label: "Diuji di Grill me") }
                ?? .init(board: board, jobTitle: "Uji")
            await photograph(IdeaMapView(board: board, center: center, status: AgentStatus(text: "Claude menunggu jawaban Anda")), height: 1250,
                             output.appending(path: "\(stageID)-\(number + 1)-peta.png"))
        }
        // Tanpa akibat, layarnya kembali menjadi daftar biasa.
        return mapped && !turns.isEmpty && turns.flatMap(\.questions).allSatisfy { question in
            question.why?.isEmpty == false && question.options.allSatisfy { question.effects[$0]?.isEmpty == false }
        }
    }

    private static func photograph(_ turn: Turn, _ index: Int, _ file: URL) async {
        let question = turn.questions[index]
        await photograph(DecisionTreeView(
            questions: [question], answers: .constant(question.options.first.map { [0: .option($0)] } ?? [:]), marksSuggestion: true,
            status: AgentStatus(text: "Claude menunggu jawaban Anda"), reply: turn.reply, isLocked: false, takesFocus: false, send: {}), height: 760, file)
    }

    private static func photograph(_ content: some View, height: CGFloat, _ file: URL) async {
        let view = NSHostingView(rootView: content
            .padding(32).frame(width: 1136, height: height, alignment: .top).background(Theme.base).foregroundStyle(Theme.text))
        let window = NSWindow(contentRect: CGRect(x: -20000, y: 0, width: 1136, height: height), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = view
        window.orderFrontRegardless()
        try? await Task.sleep(for: .seconds(1.5))
        if let image = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
            view.cacheDisplay(in: view.bounds, to: image)
            try? image.representation(using: .png, properties: [:])?.write(to: file)
        }
        window.close()
    }
}
