import Foundation

/// Giliran ticket: jatah → folder kerja → agent → commit → tes dari Nail → hasil.
extension JobRunner {
    func startTicket(_ ticketID: String, stageID: String, mode: TurnMode) {
        guard let stage = job.stage(stageID) else { return }
        guard let adapter = adapters[stage.agent] else { return apply(.ticketFailed(ticketID: ticketID, .notInstalled)) }
        let runID = UUID()
        // Giliran lama ticket ini mungkin masih menutup prosesnya; keduanya tidak boleh menulis ke folder yang sama.
        let earlier = targets.compactMap { id, target in
            if case .ticket(ticketID, _) = target { runs[id] } else { nil }
        }
        targets[runID] = .ticket(ticketID: ticketID, stageID: stageID)
        refreshThinking()
        runs[runID] = Task { [weak self] in
            for run in earlier { await run.value }
            guard let self else { return }
            if !Task.isCancelled, (try? await slots.acquire()) != nil {
                holding.insert(runID)
                if !Task.isCancelled { await turn(runID, ticketID: ticketID, stage: stage, adapter: adapter, mode: mode) }
            }
            await releaseSlot(runID)
            dropPermissions { self.permissionRuns[$0.id] == runID }
            finish(runID)
        }
    }

    private func turn(_ runID: UUID, ticketID: String, stage: Stage, adapter: any AgentAdapter, mode: TurnMode) async {
        // Ticket baru berjalan setelah dapat giliran agent, bukan saat menunggu slot.
        apply(.ticketStarted(ticketID: ticketID, stageID: stage.id))
        guard ticketStatus(ticketID) == .running(stageID: stage.id), let started = ticket(ticketID) else { return }
        records.append(RunRecord(id: runID, jobID: job.id, ticketID: ticketID, stageID: stage.id, stageName: stage.name,
                                 agent: stage.agent, start: clock()))
        func fail(_ failure: AgentFailure) {
            guard !Task.isCancelled else { return }
            close(runID, .failed)
            apply(.ticketFailed(ticketID: ticketID, failure))
        }

        if case .failure(let failure) = await prepareGit() { return fail(failure) }
        guard !Task.isCancelled else { return }
        var workplace: Workplace?
        switch await operations.openTurn(started, stage: stage, job: job, mode: mode) {
        case .failure(let failure): return fail(failure)
        case .success(nil): break
        case .success(let (git, place)?):
            // Dicatat juga kalau sudah dibatalkan, supaya branch-nya tidak hilang dari ingatan.
            apply(.ticketRecorded(ticketID: ticketID, git: git))
            workplace = place
        }
        guard !Task.isCancelled, let current = ticket(ticketID) else { return }

        let request = AgentRequest(runID: runID, jobID: job.id, stage: stage, ticket: current, request: job.briefing,
                                   documents: job.documents, designs: job.designs, workplace: workplace)
        var result: AgentResult?, failure: AgentFailure?, mark: ProcessMark?
        // Dibaca sampai alirannya habis, karena agent masih bisa menulis file sampai prosesnya benar-benar berhenti.
        for await event in adapter.run(request) where result == nil && failure == nil {
            switch event {
            case .finished(let value): result = value
            case .failed(let value): failure = value
            case .process(let new):
                mark = new
                await operations.remember(new, isRunning: true)
            case .permission(let id, let ask): await wait(id, ask, request)
            default: _ = handle(event, request: request)
            }
        }
        if let mark { await operations.remember(mark, isRunning: false) }
        guard !Task.isCancelled else { return }
        guard var result else { return fail(failure ?? .interrupted) }
        // Perintah yang meminta izin bisa habis waktunya, lalu agent selesai tanpa jawaban pemilik.
        if permissions.contains(where: { permissionRuns[$0.id] == runID }) {
            dropPermissions { permissionRuns[$0.id] == runID }
            closeWait(runID)
            apply(.permissionAnswered(ticketID: ticketID))
        }

        var changed = true
        switch await operations.closeTurn(current, stage: stage, job: job) {
        case .failure(let failure): return fail(failure)
        case .success(nil): break
        case .success(let turn?):
            for note in turn.notes { addActivity(note, request: request) }
            if stage.kind == .work, !turn.changes.isEmpty { addActivity("Mengubah \(turn.changes.count) file", request: request) }
            apply(.ticketRecorded(ticketID: ticketID, git: turn.git, changes: turn.changes))
            changed = turn.didChange
        }
        guard !Task.isCancelled else { return }
        if stage.kind == .check, stage.canRunCommands, let tests = await operations.runTests(current, job: job) {
            guard !Task.isCancelled else { return }
            apply(.ticketRecorded(ticketID: ticketID, tests: tests))
            // Agent tidak bisa memperbaiki perintah yang tidak pernah selesai.
            if tests.timedOut == true {
                return fail(.other("Perintah tes tidak selesai dalam 15 menit. Periksa perintahnya di Siapkan project, lalu lanjutkan."))
            }
            if !tests.passed, case .verdict(_, let report, let findings, let suggestions) = result {
                let tail = tests.output.split(separator: "\n", omittingEmptySubsequences: false).suffix(100).joined(separator: "\n")
                result = .verdict(passed: false, report: report, findings: ["Perintah tes gagal.\n\(tail)"] + findings, suggestions: suggestions)
            }
        }
        finish(result, request: request, changed: changed)
    }

    /// Ticket pertama menyiapkan branch pekerjaan; yang mulai bersamaan menunggu hasil yang sama.
    private func prepareGit() async -> Result<JobGit?, AgentFailure> {
        guard job.git == nil else { return .success(job.git) }
        let task = preparing ?? Task { [operations, job] in await operations.prepare(job) }
        preparing = task
        let result = await task.value
        preparing = nil
        if job.git == nil, case .success(let git?) = result { apply(.gitPrepared(git)) }
        return result
    }

    // MARK: Izin

    /// Ticket yang menunggu pemilik melepas jatahnya, supaya ticket lain bisa mulai.
    private func wait(_ id: UUID, _ ask: PermissionAsk, _ request: AgentRequest) async {
        guard !Task.isCancelled, let ticket = request.ticket else { return }
        permissions.append(PendingPermission(id: id, ticketID: ticket.id, ask: ask))
        permissionAgents[id] = request.stage.agent
        permissionRuns[id] = request.runID
        if openWaits[request.runID] == nil { openWaits[request.runID] = clock() }
        log[ticket.id, default: []].append(ActivityEntry(runID: request.runID, at: clock(), text: ask.text, isQuestion: true))
        apply(.permissionNeeded(ticketID: ticket.id, ask))
        await releaseSlot(request.runID)
    }

    public func answer(_ permission: PendingPermission, _ decision: PermissionDecision) {
        // Kartu yang sudah dijawab atau dibuang tidak boleh mengambil jatah lagi.
        guard permissions.contains(where: { $0.id == permission.id }),
              let runID = permissionRuns.removeValue(forKey: permission.id),
              // Jawaban harus ke agent yang meminta izin, bukan ke agent pengganti tahap itu.
              let agent = permissionAgents.removeValue(forKey: permission.id), let adapter = adapters[agent] else { return }
        permissions.removeAll { $0.id == permission.id }
        apply(.permissionAnswered(ticketID: permission.ticketID))
        if let next = permissions.first(where: { $0.ticketID == permission.ticketID }) {
            apply(.permissionNeeded(ticketID: next.ticketID, next.ask))
        } else {
            closeWait(runID)
        }
        if decision == .always, case .site(let site) = permission.ask {
            Task { [operations] in await operations.allow(site: site) }
        }
        let id = UUID()
        resuming[id] = (runID, Task { [weak self] in
            guard let self else { return }
            defer { resuming[id] = nil }
            if !holding.contains(runID) {
                guard (try? await slots.acquire()) != nil else { return }
                // Selama menunggu jatah, gilirannya bisa sudah berhenti atau sudah mendapat jatah dari jawaban lain.
                guard let run = runs[runID], !run.isCancelled, !holding.contains(runID) else {
                    await slots.release()
                    if runs[runID]?.isCancelled == false { await adapter.answer(permission: permission.id, decision) }
                    return
                }
                holding.insert(runID)
            }
            await adapter.answer(permission: permission.id, decision)
        })
    }

    /// Hanya melepas jatah yang memang dipegang.
    private func releaseSlot(_ runID: UUID) async {
        if holding.remove(runID) != nil { await slots.release() }
    }

    // MARK: Setelah dibuka lagi

    /// Mencocokkan pekerjaan dengan keadaan git, lalu meneruskan penggabungan dan tes gabungan yang terputus.
    /// Ticket yang sedang dikerjakan agent tidak dilanjutkan sendiri; itu keputusan pemilik.
    public func recover() async {
        guard runs.isEmpty else { return }
        for item in await operations.recover(job) {
            switch item {
            // Tes gabungan dijadwalkan sekali saja, oleh `reopened`.
            case .ticketMerged(let id): apply(.ticketMerged(ticketID: id), without: .runCombinedTests)
            case .mergedToMain: apply(.mergeFinished)
            }
        }
        apply(.mergeStopped("Penggabungan terhenti saat Nail ditutup. Coba lagi."))
        apply(.reopened)
    }

    // MARK: Menjalankan hasilnya

    /// Menyalakan app project dari branch pekerjaan. Mengembalikan alasannya kalau tidak bisa.
    public func launch() async -> String? {
        guard launched == nil, launching == nil else { return nil }
        let id = UUID(), task = Task { [operations, job] in await operations.launch(job) }
        launching = (id, task)
        let result = await task.value
        // Dihentikan selagi disiapkan.
        guard launching?.id == id else {
            if case .success(let app) = result { app.stop() }
            return nil
        }
        launching = nil
        switch result {
        case .failure(let failure): return failure.message(agent: .claude)
        case .success(let app):
            launched = app
            launchLines = []
            launchAddress = nil
            Task { [weak self] in
                for await line in app.lines {
                    guard let self, launched === app else { return }
                    launchLines = Array((launchLines + [line]).suffix(500))
                }
                if let self, launched === app { launched = nil }
            }
            Task { [weak self] in
                for await url in app.address { if let self, launched === app { launchAddress = url } }
            }
            return nil
        }
    }

    public func stopLaunched() {
        launching?.task.cancel()
        launching = nil
        launched?.stop()
        launched = nil
        launchAddress = nil
    }

    private func ticket(_ id: String) -> Ticket? { job.tickets.first { $0.id == id } }
}
