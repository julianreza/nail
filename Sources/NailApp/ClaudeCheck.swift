import Foundation
import NailCore

/// Menjalankan tahap depan dengan Claude asli dan model kecil, tanpa menyimpan apa pun di project.
enum ClaudeCheck {
    static func run(in folder: URL) async -> Int32 {
        guard let executable = await ClaudeAdapter.locate() else {
            print("GAGAL claude tidak ditemukan")
            return 1
        }
        let adapter = ClaudeAdapter(directory: folder, locate: { executable })
        let health = await adapter.health()
        print("Claude \(health.version ?? "?"), login: \(health.loggedIn)")

        async let talk = conversation(adapter)
        async let spec = document(adapter)
        async let design = screens(adapter)
        async let tickets = plan(adapter)
        let results = await [health.installed && health.loggedIn, talk, spec, design, tickets]
        return results.allSatisfy(\.self) ? 0 : 1
    }

    private static let brainstorm = "Kasir toko kecil mencatat penjualan dengan mengetik. Pemilik melihat total harian. Tanpa pembayaran online."
    private static let specText = """
        ## Tujuan
        Penjualan toko tercatat dan totalnya terlihat.

        ## Poin
        S1 Catat penjualan
        - Nama barang, jumlah, dan harga tersimpan
        S2 Total harian
        - Total sama dengan jumlah penjualan hari itu
        """

    private static func conversation(_ adapter: ClaudeAdapter) async -> Bool {
        let first = await answer(adapter, "brainstorm")
        guard case .conversation(let reply, let draft, let questions)? = first.result, let session = first.session else {
            return report("Brainstorm giliran pertama", false, "\(first)")
        }
        let asked = report("Brainstorm bertanya dengan pilihan",
                           !draft.isEmpty && questions.contains { $0.options.count >= 2 }, "\(reply) \(questions)")
        // Pesan kedua tidak menyebut isinya, jadi draf yang tetap membahas penjualan membuktikan sesinya diingat.
        let second = await answer(adapter, "brainstorm", session: session,
                                  message: "Terserah Anda untuk semuanya. Jangan bertanya lagi.")
        guard case .conversation(_, let next, _)? = second.result else {
            return report("Brainstorm giliran kedua", false, "\(second)")
        }
        return report("Brainstorm melanjutkan sesi yang sama",
                      second.session == session && next.localizedCaseInsensitiveContains("penjualan"), next) && asked
    }

    private static func document(_ adapter: ClaudeAdapter) async -> Bool {
        let output = await answer(adapter, "spec", documents: ["brainstorm": brainstorm])
        guard case .document(let text)? = output.result else { return report("Spec", false, "\(output)") }
        return report("Spec memiliki poin bernomor", SpecDocument(text)?.points.isEmpty == false, text)
    }

    private static func screens(_ adapter: ClaudeAdapter) async -> Bool {
        let output = await answer(adapter, Stage.designID, documents: ["spec": specText + "\n\nGambar satu layar ponsel saja, sesederhana mungkin."])
        guard case .design(_, let screens)? = output.result else { return report("Desain UI", false, "\(output)") }
        let missing = screens.flatMap { screen in DesignTheme.variables.map(\.name).filter { !screen.html.contains("\($0):") || !screen.html.contains("var(\($0)") } }
        print("  variabel tema: \(screens.allSatisfy(DesignTheme.fits) ? "lengkap" : "KURANG"), tidak terpakai: \(missing)")
        return report("Desain UI mengirim layar tanpa skrip",
                      screens.allSatisfy { $0.html.contains("<") && !$0.html.contains("<script") }, screens.map(\.name).joined(separator: ", "))
    }

    private static func plan(_ adapter: ClaudeAdapter) async -> Bool {
        let output = await answer(adapter, "ticket", documents: ["spec": specText])
        guard case .tickets(let tickets, let points)? = output.result else { return report("Ticket", false, "\(output)") }
        let issues = checkTicketPlan(tickets, specPoints: points)
        let summary = tickets.map { "\($0.id) \($0.title)\($0.isScreen ? " [Layar]" : "") menunggu \($0.dependsOn)" }.joined(separator: "; ")
        return report("Rencana ticket sah dan memiliki layar",
                      points == ["S1", "S2"] && !issues.contains(where: \.blocksApproval) && tickets.contains(where: \.isScreen),
                      summary + " \(issues.map(\.message))")
    }

    private struct Output {
        var result: AgentResult?
        var session: String?
        var failure: AgentFailure?
    }

    private static func answer(_ adapter: ClaudeAdapter, _ stageID: String, documents: [String: String] = [:],
                               session: String? = nil, message: String? = nil) async -> Output {
        var stage = Workflow.builtIns[0].stage(stageID)!
        stage.model = "haiku"
        var output = Output()
        let request = AgentRequest(jobID: UUID(), stage: stage, request: "App pencatat penjualan untuk toko kecil.",
                                   documents: documents, sessionID: session, message: message)
        for await event in adapter.run(request) {
            switch event {
            case .finished(let result): output.result = result
            case .session(let id): output.session = id
            case .failed(let failure): output.failure = failure
            default: break
            }
        }
        return output
    }

    @discardableResult
    private static func report(_ name: String, _ passed: Bool, _ detail: String) -> Bool {
        print("\(passed ? "LULUS" : "GAGAL") \(name)\n    \(detail.prefix(900).replacingOccurrences(of: "\n", with: "\n    "))")
        return passed
    }
}
