import Foundation
import NailCore
import NailStore

/// Develop dengan Claude asli. Memakai kuota pemilik, jadi hanya dijalankan kalau diminta.
extension ProjectCheck {
    /// `batas` menjalankan `batas.sh` milik project lewat agent, `fitur` sampai Gabung. `mulai` berjalan sampai dimatikan
    /// paksa dari luar, lalu `lanjut` membuka status yang sama. `peran` memeriksa cara kerja dan model dari peran Developer.
    static func liveDevelop(in project: URL, state: URL, step: String) async -> Int32 {
        setvbuf(stdout, nil, _IOLBF, 0)
        let begin = Date()
        var failures = 0
        func say(_ text: String) { print(String(format: "%4.0f dtk  %@", Date().timeIntervalSince(begin), text)) }
        func check(_ name: String, _ passed: Bool) {
            say("\(passed ? "LULUS" : "GAGAL") \(name)")
            if !passed { failures += 1 }
        }
        let mark = "SELESAI-DEV"
        let opened = AppModel.openStore(at: state)
        if let problem = opened.problem { print(problem); return 1 }
        let model = AppModel(store: opened.store)
        let suite = "nail-uji-\(UUID().uuidString)"
        defer { UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite) }

        let runner: JobRunner
        if step == "lanjut" {
            guard let saved = model.runners.first(where: { $0.job.folder != nil }) else { print("Tidak ada pekerjaan"); return 1 }
            runner = saved
            check("ticket yang terputus menunggu pemilik", runner.job.tickets.contains { $0.status == .needsOwner(.interrupted) })
            check("tidak ada proses yang tercatat lagi", (try? model.store?.processes())?.isEmpty == true)
            runner.job.tickets.filter { $0.status == .needsOwner(.interrupted) }.forEach { model.resume($0.id, on: runner) }
        } else {
            if let problem = model.addFolder(project) { print(problem); return 1 }
            guard let folder = model.folders.first(where: { $0.path == project.path }),
                  let request = try? String(contentsOf: project.appending(path: "permintaan-\(step).txt"), encoding: .utf8) else {
                print("permintaan-\(step).txt tidak ada")
                return 1
            }
            var workflow = step == "fitur" ? Workflow.builtIns[0] : Workflow.builtIns[2]
            // Tahap sebelum rencana ticket sudah diuji `--project-verify`.
            if let plan = workflow.stages.firstIndex(where: { $0.kind == .ticketSplit }) {
                workflow.stages.removeFirst(plan)
                let kept = Set(workflow.stages.map(\.id))
                for index in workflow.stages.indices { workflow.stages[index].inputs.removeAll { !kept.contains($0) } }
            }
            if step == "peran" {
                // Modelnya dari peran, bukan tahap, supaya jalur itu ikut teruji.
                workflow = workflow.staffed(by: Role.builtIns.map { role in
                    var role = role
                    role.model = "haiku"
                    if role.id == "developer" { role.way += " Akhiri setiap ringkasan dengan kata \(mark)." }
                    return role
                })
            } else {
                for index in workflow.stages.indices { workflow.stages[index].model = "haiku" }
            }
            workflow.id = "uji-\(step)"
            runner = JobRunner(job: Job(project: folder.name, title: "Uji \(step)", request: request, workflow: workflow, folder: folder.path),
                               adapters: model.agentsForFolder(folder.url), slots: model.slots, operations: model.operations(for: folder.url))
            model.insert(runner)
            await model.saveProfile(.guess(at: project), for: runner)
            if step == "batas" {
                let health = await model.checkClaude(remembering: UserDefaults(suiteName: suite) ?? .standard)
                check("versi Claude dikenali", health == nil)
                if let health { say("\(health)") }
            }
            model.start(runner)
        }

        var seen: [String: Int] = [:], last = "", isDone = false
        let limit = Date().addingTimeInterval(30 * 60)
        while !isDone, Date() < limit {
            try? await Task.sleep(for: .milliseconds(300))
            let now = "\(runner.job.phase) " + runner.job.tickets.map { "\($0.id):\($0.status)" }.joined(separator: " | ")
            if now != last { say(now); last = now }
            for (key, lines) in runner.activity.sorted(by: { $0.key < $1.key }) {
                for line in lines.dropFirst(seen[key] ?? 0) { say("  \(key) \(line.prefix(220))") }
                seen[key] = lines.count
            }
            for permission in runner.permissions {
                say("  izin \(permission.ticketID): \(permission.ask) → Tolak")
                model.answer(permission, on: runner, .deny)
            }
            if let prompt = runner.job.stagePrompt { say("Berhenti: \(prompt.reason)"); check("semua tahap berhasil", false); break }
            if step == "batas", runner.job.tickets.first?.changes != nil { isDone = true; continue }
            if case .blocked(let reason)? = model.setups[runner.id] { say(reason); check("project siap", false); break }
            let stuck = runner.job.tickets.filter { if case .needsOwner(let reason) = $0.status { !reason.isPermission } else { false } }
            if !stuck.isEmpty, runner.thinking.isEmpty { check("tidak ada ticket yang macet", false); break }
            guard let decision = runner.ownerDecision, runner.canRun(decision), !model.starting.contains(runner.id) else {
                isDone = runner.job.phase == .merged
                continue
            }
            switch decision {
            case .approve where runner.job.isPlanSaved:
                for ticket in runner.job.tickets { say("  \(ticket.id) \(ticket.title) menunggu \(ticket.dependsOn)") }
            case .satisfied:
                say("Tes gabungan: \(runner.job.combinedTests?.passed == true) \(runner.job.combinedTests?.summary ?? "")")
                let problem = await runner.launch()
                for _ in 0..<100 where runner.launchAddress == nil && runner.launched != nil { try? await Task.sleep(for: .milliseconds(100)) }
                var body: String?
                if let address = runner.launchAddress { body = (try? await URLSession.shared.data(from: address)).map { String(decoding: $0.0, as: UTF8.self) } }
                check("app bisa dijalankan dan dibuka", problem == nil && body?.isEmpty == false)
                say("  \(problem ?? runner.launchAddress?.absoluteString ?? "tanpa alamat")")
            default: break
            }
            say("Tombol: \(decision.button)")
            model.decide(decision, on: runner)
            try? await Task.sleep(for: .milliseconds(500))
            if let problem = runner.job.mergeProblem { say(problem); check("Gabung berhasil", false); break }
        }
        check("selesai", isDone)
        if step == "peran" {
            // Setiap ringkasan ditulis setelah "Menyusun hasil"; milik QA berupa jumlah kriteria.
            let done = runner.records.count { $0.stageID == "develop" && $0.outcome == .succeeded }
            let marked = runner.log.values.flatMap { $0 }.count { $0.text.contains(mark) }
            check("setiap ringkasan Developer mengikuti cara kerjanya (\(marked) dari \(done))", done > 0 && marked == done)
        }
        for ticket in runner.job.tickets {
            say("\(ticket.id) \(ticket.title) · tes \(ticket.tests.map { "\($0.passed)" } ?? "-") · \(ticket.changes?.map(\.path).joined(separator: ", ") ?? "-")")
            ticket.findings.forEach { say("   temuan: \($0.prefix(300))") }
        }
        if step == "batas" { say("worktree: \(state.appending(path: "worktrees/\(runner.job.id.uuidString)/T01").path)") }
        model.quit()
        try? await Task.sleep(for: .seconds(4))
        return failures == 0 ? 0 : 1
    }
}
