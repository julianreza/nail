import Foundation
import NailCore

/// Pemeriksaan project nyata lewat tindakan yang sama dengan tombol di app. Statusnya
/// disimpan di folder sementara, bukan di penyimpanan pemilik.
@MainActor
enum ProjectCheck {
    /// Dengan agent contoh, tanpa kuota.
    static func offline(_ check: (String, Bool) -> Void) async {
        let root = FileManager.default.temporaryDirectory.appending(path: "nail-periksa-\(UUID().uuidString)")
        let project = root.appending(path: "nail")
        try? FileManager.default.createDirectory(at: project, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = JobStore(directory: root.appending(path: "status"))
        func open() -> AppModel { AppModel.demo(speed: 0, store: store) { _ in DemoData.adapters(speed: 0) } }

        let model = open()
        let demoJobs = model.runners.count
        check("skill lima tahap depan ikut terpasang",
              ["brainstorm", "grill", "spec", "desain-ui", "ticket"].allSatisfy { AppModel.skills.text($0) != nil })
        check("folder rumah ditolak", model.addFolder(FileManager.default.homeDirectoryForCurrentUser) != nil && model.folders.isEmpty)
        check("folder bernama sama dengan project contoh dibedakan",
              model.addFolder(project) == nil && model.newJobProject == "nail (\(root.lastPathComponent))")
        check("memilih folder yang sama tidak menggandakannya", model.addFolder(project) == nil && model.folders.count == 1)
        check("folder project belum disentuh", (try? FileManager.default.contentsOfDirectory(atPath: project.path))?.isEmpty == true)

        let waiting = model.attention.count
        let runner = model.startJob(project: model.newJobProject, title: "Kasir", request: "Catat penjualan", workflow: Workflow.builtIns[0],
                                    theme: DesignTheme(backdrop: .dark))
        await drive(runner, model)
        check("pekerjaan nyata berhenti di rencana ticket", runner.job.isPlanSaved && runner.ownerDecision == nil)
        check("rencana tersimpan tidak dihitung Butuh Anda", !model.attention.contains { $0.jobID == runner.id } && waiting > 0)
        let folder = project.appending(path: "docs/ai/kasir")
        check("tema yang dipilih di awal langsung dipakai desainnya",
              runner.job.theme?.backdrop == .dark && runner.job.documents[Stage.designID]?.contains("`--latar`: #17191C") == true)
        let written = (FileManager.default.enumerator(atPath: folder.path)?.allObjects as? [String] ?? []).filter { $0.hasSuffix(".md") }
        check("dokumen dan ticket ada di docs/ai", written.count == 4 + runner.job.tickets.count)

        try? await Task.sleep(for: .milliseconds(100))
        let again = open()
        check("project dan pekerjaan kembali setelah app dibuka lagi",
              again.folders == model.folders && again.runners.count == demoJobs + 1
              && again.runners.first?.job.isPlanSaved == true && again.runners.first?.conflicts.isEmpty == true)
        try? Data("Spec dari editor".utf8).write(to: folder.appending(path: "03-spec.md"))
        again.syncFiles()
        check("file yang diubah di luar Nail ditanyakan", again.runners.first?.conflicts.first?.stageID == "spec")
        model.quit()
        again.quit()
    }

    /// Dengan Claude asli dan model kecil: satu ide dari Brainstorm sampai rencana ticket.
    static func live(in project: URL, request: String?) async -> Int32 {
        var failures = 0
        func check(_ name: String, _ passed: Bool) {
            print("\(passed ? "LULUS" : "GAGAL") \(name)")
            if !passed { failures += 1 }
        }
        let state = FileManager.default.temporaryDirectory.appending(path: "nail-status-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: state) }
        let store = JobStore(directory: state)
        let model = AppModel(store: store)
        if let problem = model.addFolder(project) { print(problem); return 1 }
        var workflow = Workflow.builtIns[0]
        for index in workflow.stages.indices { workflow.stages[index].model = "haiku" }
        let start = Date()
        let runner = model.startJob(project: model.newJobProject, title: "Catat penjualan",
                                    request: request ?? "App web sangat sederhana untuk mencatat penjualan toko kecil. Satu halaman, satu pemakai.", workflow: workflow,
                                    theme: DesignTheme.presets[1].theme)
        await drive(runner, model) { print(String(format: "  %3.0f dtk  %@", Date().timeIntervalSince(start), $0)) }
        check("Claude asli sampai rencana ticket", runner.job.isPlanSaved)
        let screens = runner.job.designs[Stage.designID] ?? []
        check("desain mengikuti tema pilihan dan bisa diganti lagi",
              !screens.isEmpty && screens.allSatisfy { DesignTheme.fits($0) && $0.html.localizedCaseInsensitiveContains("#B4472A") })
        check("rencana ticketnya sah", !checkTicketPlan(runner.job.tickets, specPoints: runner.job.specPoints).contains(where: \.blocksApproval))
        check("ada ticket Layar", runner.job.tickets.contains(where: \.isScreen))
        check("dokumen tersimpan tanpa masalah", runner.filesError == nil && runner.conflicts.isEmpty && runner.files.folder != nil)
        try? await Task.sleep(for: .milliseconds(200))
        let again = AppModel(store: store)
        check("status kembali setelah dibuka lagi",
              again.runners.first?.job.isPlanSaved == true && again.runners.first?.job.tickets == runner.job.tickets)
        return failures == 0 ? 0 : 1
    }

    /// Menekan tombol keputusan sampai pekerjaannya berhenti sendiri. Pertanyaan dijawab dengan pilihan pertamanya.
    private static func drive(_ runner: JobRunner, _ model: AppModel, log: (String) -> Void = { _ in }) async {
        var rounds: [String: Int] = [:]
        for _ in 0..<40 {
            await runner.waitUntilIdle()
            // Agent contoh selalu bertanya lagi, jadi jumlah putarannya dibatasi.
            if let stageID = runner.job.activeStage?.id, let asked = runner.questions[stageID], rounds[stageID, default: 0] < 4,
               let reply = questionReply(asked, answers: Dictionary(uniqueKeysWithValues: asked.enumerated().compactMap { index, question in
                   question.options.first.map { (index, .option($0)) }
               })) {
                rounds[stageID, default: 0] += 1
                log("\(stageID): \(asked.map { "\($0.text) [\($0.options.joined(separator: " | "))]" }.joined(separator: " // "))")
                runner.say(reply, stageID: stageID)
                continue
            }
            if let prompt = runner.job.stagePrompt { return log(prompt.reason) }
            guard let decision = runner.ownerDecision else { return log("Berhenti: \(runner.job.statusLine)") }
            log("\(decision.stageID ?? "") selesai, \(decision.button)")
            model.decide(decision, on: runner)
        }
    }
}
