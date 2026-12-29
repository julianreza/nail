#if os(macOS)
import Darwin
import Foundation

/// Mengerjakan ticket di project nyata. Setiap ticket memiliki branch dan worktree sendiri, dan folder project baru berubah
/// di `mergeToMain`.
///
/// `worktrees/<id pekerjaan>/pekerjaan` untuk branch pekerjaan, dan `worktrees/<id pekerjaan>/T01` untuk ticket.
public struct ProjectOperations: JobOperations {
    private let root: URL
    private let worktrees: URL
    private let cache: URL
    private let profile: @Sendable () async -> ProjectProfile
    private let saveProfile: @Sendable (ProjectProfile) async -> Void
    private let note: @Sendable (ProcessMark, Bool) async -> Void
    private let repo: GitRepository

    /// Batas perintah pasang dan tes.
    private static let commandLimit = Duration.seconds(15 * 60)
    private static let gitFailed = AgentFailure.other("Git gagal di project ini. Periksa ruang disk dan foldernya, lalu coba lagi.")

    public init(root: URL, worktrees: URL, cache: URL, profile: @escaping @Sendable () async -> ProjectProfile,
                saveProfile: @escaping @Sendable (ProjectProfile) async -> Void,
                remember: @escaping @Sendable (ProcessMark, Bool) async -> Void) {
        self.root = root
        self.worktrees = worktrees
        self.cache = cache
        self.profile = profile
        self.saveProfile = saveProfile
        note = remember
        repo = GitRepository(root: root)
    }

    public func remember(_ mark: ProcessMark, isRunning: Bool) async { await note(mark, isRunning) }

    public func allow(site: String) async {
        var profile = await profile()
        if profile.allow(site: site) { await saveProfile(profile) }
    }

    // MARK: Folder kerja

    public func prepare(_ job: Job) async -> Result<JobGit?, AgentFailure> {
        await inRepo {
            let profile = await profile()
            if let git = job.git {
                try await openJobFolder(job, git, profile)
                return git
            }
            if let issue = await GitRepository.issue(at: root) { throw AgentFailure.other(issue.message) }
            let target = try await repo.currentBranch(), base = try await repo.head("HEAD")
            let name = "nail/" + slug(job.title, or: "pekerjaan")
            var branch = name, number = 2
            while await exists(branch) {
                branch = "\(name)-\(number)"
                number += 1
            }
            // Sisa dari percobaan yang terputus sebelum tercatat; belum ada ticket yang memakainya.
            let folder = jobFolder(job)
            if FileManager.default.fileExists(atPath: folder.path) { try await repo.removeWorktree(folder) }
            try await repo.createBranch(branch, at: base)
            let git = JobGit(target: target, base: base, branch: branch)
            try await openJobFolder(job, git, profile)
            return git
        }
    }

    public func openTurn(_ ticket: Ticket, stage: Stage, job: Job, mode: TurnMode) async -> Result<(TicketGit, Workplace)?, AgentFailure> {
        guard let jobGit = job.git else { return .failure(Self.gitFailed) }
        let folder = self.folder(ticket.id, job), profile = await profile()
        let excluded = Self.excluded(profile)
        let opened: Result<(git: TicketGit, notes: [String], needsSetup: Bool), AgentFailure> = await inRepo {
            let base = try await repo.head(jobGit.branch)
            var git = ticket.git ?? TicketGit(branch: "\(jobGit.branch)-\(Self.safe(ticket.id))", base: base)
            if await !exists(git.branch) { try await repo.createBranch(git.branch, at: jobGit.branch) }
            if try await ensureWorktree(folder, branch: git.branch) { copyFiles(profile, into: folder) }

            if mode == .restart, let start = git.stageStarts[stage.id] {
                try await repo.reset(folder, to: start, keepingAs: git.branch, excluding: excluded)
            }
            if mode == .start || git.stageStarts[stage.id] == nil { git.stageStarts[stage.id] = try await repo.head(git.branch) }

            var notes: [String] = [], merged = false
            if stage.kind == .work {
                // Penggabungan yang belum selesai diteruskan apa adanya.
                var sources: [String] = []
                if ticket.resolvesTarget == true { sources.append(jobGit.target) }
                if ticket.hasRetriedConflict { sources.append(jobGit.branch) }
                for source in sources where try await !repo.isMerging(folder) {
                    guard try await !repo.contains(repo.head(source), in: git.branch) else { continue }
                    try await saveLeftovers(folder, ticket: ticket, excluded: excluded)
                    merged = true
                    _ = try await repo.merge(source, into: folder, keepConflict: true)
                }
                if try await repo.isMerging(folder) {
                    notes.append("Ada penggabungan yang belum selesai karena bentrok. Jalankan `git status` untuk melihat semua file yang bentrok, termasuk yang tanpa tanda, lalu selesaikan di file-nya. Jangan menjalankan `git add` atau `git commit`.")
                }
            }
            git.base = try await repo.mergeBase(jobGit.branch, git.branch)
            return (git, notes, merged)
        }
        switch opened {
        case .failure(let failure): return .failure(failure)
        case .success(let turn):
            if let failure = await setUp(folder, profile: profile, force: turn.needsSetup) { return .failure(failure) }
            return await inRepo {
                var changes = "", tests: [String] = []
                if stage.kind == .check {
                    changes = Self.shortened(try await repo.diff(from: turn.git.base, to: turn.git.branch, path: nil))
                    tests = try await repo.changes(from: turn.git.base, to: turn.git.branch)
                        .filter { $0.kind != .added && profile.isTestFile($0.path) }.map(\.path)
                }
                let limits = limits(folder, profile)
                return (turn.git, Workplace(limits: limits, environment: environment(profile).merging(limits.environment) { $1 },
                                            changes: changes, changedTests: tests, notes: turn.notes))
            }
        }
    }

    public func closeTurn(_ ticket: Ticket, stage: Stage, job: Job) async -> Result<TurnResult?, AgentFailure> {
        guard var git = ticket.git, let jobGit = job.git else { return .failure(Self.gitFailed) }
        let folder = self.folder(ticket.id, job), profile = await profile()
        let excluded = Self.excluded(profile)
        return await inRepo {
            var notes: [String] = []
            let marked = try await repo.conflictMarkers(in: folder)
            guard marked.isEmpty else {
                throw AgentFailure.other("Masih ada tanda bentrok di \(marked.count) file. Lanjutkan untuk menyelesaikannya.")
            }
            if stage.kind == .check {
                let thrown = try await dirty(folder, excluded).filter { !stage.canRunCommands || $0.isSymlink || !profile.isTestFile($0.path) }.map(\.path)
                if !thrown.isEmpty {
                    try await repo.restore(thrown, to: git.branch, in: folder)
                    notes.append("Perubahan \(stage.name) di luar file tes dibuang: \(thrown.joined(separator: ", "))")
                }
            }
            for item in try await dirty(folder, excluded) where Self.isStray(item, ticket: ticket, profile: profile) {
                guard let name = moveToInbox(item.path, from: folder, ticket: ticket.id) else { continue }
                notes.append("\(item.path) dipindahkan ke docs/ai/inbox/\(name)")
            }
            _ = try await repo.commit(folder, message: "\(ticket.id) \(ticket.title): \(stage.name)", excluding: excluded)
            let head = try await repo.head(git.branch)
            git.head = head
            git.base = try await repo.mergeBase(jobGit.branch, git.branch)
            return TurnResult(git: git, changes: try await repo.changes(from: git.base, to: head), notes: notes,
                              didChange: head != git.stageStarts[stage.id])
        }
    }

    // MARK: Perintah project

    public func runTests(_ ticket: Ticket, job: Job) async -> TestRun? {
        await runTests(in: folder(ticket.id, job), profile: await profile())
    }

    public func runCombinedTests(job: Job) async -> CombinedTests {
        let folder = jobFolder(job), profile = await profile()
        guard let git = job.git, case .success = await inRepo({ try await openJobFolder(job, git, profile) }) else {
            return CombinedTests(passed: false, summary: Self.gitFailed.message(agent: .claude))
        }
        // Ticket bisa menambah paket baru.
        if let failure = await setUp(folder, profile: profile, force: true) {
            return CombinedTests(passed: false, summary: failure.message(agent: .claude))
        }
        let run = await runTests(in: folder, profile: profile)
        guard run.command != nil else { return CombinedTests(passed: true, summary: "Project ini tidak memiliki tes otomatis") }
        return CombinedTests(passed: run.passed, summary: run.passed ? "Semua tes lulus" : "Tes gabungan gagal", output: run.output)
    }

    /// Memasang dan menjalankan tes di folder sementara, tanpa menyentuh folder project.
    public func tryProfile(_ profile: ProjectProfile) async -> (setup: TestRun?, tests: TestRun?) {
        let id = UUID().uuidString.prefix(8).lowercased(), branch = "nail/coba-\(id)"
        let folder = worktrees.appendingPathComponent("coba-\(id)")
        let opened: Result<Bool, AgentFailure> = await inRepo {
            try await repo.createBranch(branch, at: "HEAD")
            try await ensureWorktree(folder, branch: branch)
            copyFiles(profile, into: folder)
            return true
        }
        var setup: TestRun?, tests: TestRun?
        if case .failure(let failure) = opened {
            setup = TestRun(command: nil, passed: false, output: failure.message(agent: .claude))
        } else {
            if !profile.setup.isEmpty { setup = await run(profile.setup, in: folder, profile: profile, network: .open) }
            if setup?.passed != false, !profile.test.isEmpty { tests = await run(profile.test, in: folder, profile: profile, network: .local) }
        }
        _ = await inRepo {
            try? await repo.removeWorktree(folder)
            try await repo.deleteBranch(branch)
        }
        return (setup, tests)
    }

    /// Sisa `tryProfile` yang terputus karena Nail ditutup. Hanya branch yang foldernya masih ada di tempat milik Nail.
    public func removeTrials() async {
        let names = ((try? FileManager.default.contentsOfDirectory(atPath: worktrees.path)) ?? []).filter { $0.hasPrefix("coba-") }
        for name in names where name.wholeMatch(of: /coba-[0-9a-f]{8}/) != nil {
            _ = await inRepo {
                guard await exists("nail/\(name)") else { return }
                try await repo.removeWorktree(worktrees.appendingPathComponent(name))
                try await repo.deleteBranch("nail/\(name)")
            }
        }
    }

    public func launch(_ job: Job) async -> Result<LaunchedApp, AgentFailure> {
        let profile = await profile(), folder = jobFolder(job)
        guard !profile.run.isEmpty else { return .failure(.other("Perintah untuk menjalankan app belum diisi di Siapkan project.")) }
        guard let git = job.git else { return .failure(Self.gitFailed) }
        if case .failure(let failure) = await inRepo({ try await openJobFolder(job, git, profile) }) { return .failure(failure) }
        if let failure = await setUp(folder, profile: profile, force: false) { return .failure(failure) }
        let port = Self.freePort(), environment = environment(profile, port: port)
        let process = sandboxedProcess(profile.run, limits: limits(folder, profile), network: .open, environment: environment)
        let (lines, line) = AsyncStream.makeStream(of: String.self, bufferingPolicy: .bufferingNewest(1000))
        let (address, found) = AsyncStream.makeStream(of: URL.self, bufferingPolicy: .bufferingOldest(1))
        do {
            let mark = try process.start { data in
                let text = Self.plain(String(decoding: data, as: UTF8.self))
                line.yield(text)
                if let url = Self.address(in: text) {
                    found.yield(url)
                    found.finish()
                }
            }
            process.closeInput()
            await note(mark, true)
            // Banyak server tidak menyebut alamatnya, jadi portnya juga dicoba.
            let probe = Task {
                for _ in 0..<240 where !Task.isCancelled {
                    if Self.answers(port) {
                        if let url = URL(string: "http://localhost:\(port)") { found.yield(url) }
                        return found.finish()
                    }
                    try? await Task.sleep(for: .milliseconds(500))
                }
            }
            Task {
                _ = await process.wait()
                probe.cancel()
                process.stop()
                line.finish()
                found.finish()
                await note(mark, false)
            }
            return .success(LaunchedApp(lines: lines, address: address) { process.stop() })
        } catch {
            return .failure(.other("App project tidak bisa dijalankan."))
        }
    }

    private func runTests(in folder: URL, profile: ProjectProfile) async -> TestRun {
        guard !profile.test.isEmpty else { return TestRun(command: nil, passed: true, output: "") }
        let result = await oneByOne(profile) { await run(profile.test, in: folder, profile: profile, network: .local) }
        // Semua yang perlu sudah di-commit, jadi sisanya buatan tes, misalnya laporan cakupan.
        _ = await inRepo { try await discard(dirty(folder, Self.excluded(profile)), in: folder) }
        return result
    }

    /// Nil kalau berhasil atau tidak perlu. Penandanya di luar worktree, supaya tidak bisa diubah agent.
    private func setUp(_ folder: URL, profile: ProjectProfile, force: Bool) async -> AgentFailure? {
        let mark = folder.appendingPathExtension("siap")
        guard !profile.setup.isEmpty, force || (try? String(contentsOf: mark, encoding: .utf8)) != profile.setup else { return nil }
        let excluded = Self.excluded(profile)
        let before = await inRepo { try await Set(dirty(folder, excluded).map(\.path)) }
        let result = await oneByOne(profile) { await run(profile.setup, in: folder, profile: profile, network: .open) }
        guard result.passed else {
            return .other("Perintah pasang gagal. Coba perintahnya di Siapkan project, lalu ulangi.")
        }
        // File yang diubah pemasangan, misalnya lockfile, bukan hasil kerja ticket.
        if case .success(let before) = before {
            _ = await inRepo { try await discard(dirty(folder, excluded).filter { !before.contains($0.path) }, in: folder) }
        }
        try? Data(profile.setup.utf8).write(to: mark)
        return nil
    }

    private func run(_ command: String, in folder: URL, profile: ProjectProfile, network: SandboxNetwork) async -> TestRun {
        let process = sandboxedProcess(command, limits: limits(folder, profile), network: network, environment: environment(profile))
        let result = await withTaskCancellationHandler {
            let mark = try? process.start { _ in }
            process.closeInput()
            if let mark { await note(mark, true) }
            let result = await process.wait(timeout: Self.commandLimit)
            // Server yang ditinggalkan tes ikut berhenti.
            process.stop()
            if let mark { await note(mark, false) }
            return result
        } onCancel: {
            process.stop()
        }
        let output = Self.plain(result.output) + (result.timedOut ? "\nDihentikan karena melewati 15 menit." : "")
        return TestRun(command: command, passed: result.succeeded, output: output, timedOut: result.timedOut ? true : nil)
    }

    // MARK: Menggabung

    public func mergeTicket(_ ticketID: String, job: Job) async -> TicketMerge {
        guard let jobGit = job.git, let branch = job.tickets.first(where: { $0.id == ticketID })?.git?.branch else {
            return .failed("Hasil ticket ini tidak ditemukan. Ulangi ticketnya.")
        }
        let folder = jobFolder(job), profile = await profile(), excluded = Self.excluded(profile)
        let result: Result<TicketMerge, AgentFailure> = await inRepo {
            try await openJobFolder(job, jobGit, profile)
            try await clearJobFolder(job, jobGit, excluded)
            guard case .merged = try await repo.merge(branch, into: folder, keepConflict: false) else { return .conflicted }
            await removeTicketFolder(ticketID, job)
            return .merged
        }
        switch result {
        case .success(let merge): return merge
        case .failure(let failure): return .failed(failure.message(agent: .claude))
        }
    }

    public func mergeToMain(job: Job) async -> FinalMerge {
        guard let git = job.git else { return .stopped("Branch pekerjaan ini tidak ditemukan.") }
        let folder = jobFolder(job), profile = await profile(), excluded = Self.excluded(profile)
        // Diulang kalau branch tujuan maju lagi selama tes berjalan.
        for _ in 0..<3 {
            let forward: Result<ForwardBlock?, AgentFailure> = await inRepo {
                do throws(ForwardBlock) { try await repo.fastForward(git.target, to: git.branch) } catch { return error }
                return nil
            }
            switch forward {
            case .failure(let failure): return .stopped(failure.message(agent: .claude))
            case .success(nil):
                await cleanUp(job, git)
                return .merged
            case .success(.wrongBranch(let current)):
                return .stopped("Folder project sedang berada di \(current.isEmpty ? "luar branch" : "branch \(current)"). Pindah ke \(git.target) dulu.")
            case .success(.uncommitted(let paths)):
                let names = paths.prefix(5).joined(separator: ", ") + (paths.count > 5 ? ", dan \(paths.count - 5) lainnya" : "")
                return .stopped("Ada perubahan di folder project yang belum di-commit: \(names). Commit atau pindahkan dulu.")
            case .success(.failed):
                return .stopped(Self.gitFailed.message(agent: .claude))
            case .success(.diverged):
                let merge: Result<MergeOutcome, AgentFailure> = await inRepo {
                    try await openJobFolder(job, git, profile)
                    try await clearJobFolder(job, git, excluded)
                    return try await repo.merge(git.target, into: folder, keepConflict: false)
                }
                switch merge {
                case .failure(let failure): return .stopped(failure.message(agent: .claude))
                case .success(.conflicted): return .conflicted
                case .success(.merged):
                    let tests = await runCombinedTests(job: job)
                    guard tests.passed else { return .testsFailed(tests) }
                }
            }
        }
        return .stopped("Branch \(git.target) terus berubah selama tes berjalan. Coba lagi sebentar lagi.")
    }

    /// Kegagalan di sini tidak membatalkan penggabungan yang sudah selesai.
    private func cleanUp(_ job: Job, _ git: JobGit) async {
        let excluded = Self.excluded(await profile())
        _ = await inRepo {
            for ticket in job.tickets where ticket.git != nil {
                if ticket.status != .merged { try? await saveLeftovers(folder(ticket.id, job), ticket: ticket, excluded: excluded) }
                await removeTicketFolder(ticket.id, job)
                // Ticket yang dibatalkan tetap menyimpan branch-nya.
                if ticket.status == .merged, let branch = ticket.git?.branch { try? await repo.deleteBranch(branch) }
            }
            try? await repo.removeWorktree(jobFolder(job))
            try? FileManager.default.removeItem(at: jobFolder(job).appendingPathExtension("siap"))
            try? await repo.deleteBranch(git.branch)
            // Hanya folder kosong yang bisa dihapus dengan cara ini.
            rmdir(jobFolder(job).deletingLastPathComponent().path)
        }
    }

    public func recover(_ job: Job) async -> [Recovery] {
        guard let git = job.git else { return [] }
        let result: Result<[Recovery], AgentFailure> = await inRepo {
            if job.phase == .merging {
                let target = try await repo.head(git.target)
                // Branch pekerjaan baru dihapus setelah penggabungannya berhasil.
                guard await exists(git.branch) else { return [.mergedToMain] }
                return try await repo.contains(repo.head(git.branch), in: target) ? [.mergedToMain] : []
            }
            var found: [Recovery] = []
            for ticket in job.tickets where ticket.isPassed && !ticket.status.isFinished {
                guard let branch = ticket.git?.branch, await exists(branch),
                      try await repo.contains(repo.head(branch), in: git.branch) else { continue }
                await removeTicketFolder(ticket.id, job)
                found.append(.ticketMerged(ticket.id))
            }
            return found
        }
        if job.phase == .merging, case .success([.mergedToMain]) = result { await cleanUp(job, git) }
        return (try? result.get()) ?? []
    }

    // MARK: Bagian kecil git

    /// Satu operasi per project. Kesalahan git tidak diteruskan, karena isinya bisa memuat letak file.
    private func inRepo<T: Sendable>(_ body: () async throws -> T) async -> Result<T, AgentFailure> {
        let queue = Queues.shared.queue("git", root)
        do {
            try await queue.acquire()
        } catch { return .failure(.interrupted) }
        let result: Result<T, AgentFailure>
        do {
            result = .success(try await body())
        } catch let failure as AgentFailure {
            result = .failure(failure)
        } catch let issue as GitIssue {
            result = .failure(.other(issue.message))
        } catch {
            result = .failure(Self.gitFailed)
        }
        await queue.release()
        return result
    }

    private func oneByOne(_ profile: ProjectProfile, _ body: () async -> TestRun) async -> TestRun {
        guard profile.testsOneByOne else { return await body() }
        let queue = Queues.shared.queue("tes", root)
        do {
            try await queue.acquire()
        } catch { return TestRun(command: profile.test, passed: false, output: "Dihentikan.") }
        let result = await body()
        await queue.release()
        return result
    }

    private func exists(_ branch: String) async -> Bool { (try? await repo.head("refs/heads/\(branch)")) != nil }

    /// Benar kalau foldernya baru dibuat.
    @discardableResult
    private func ensureWorktree(_ folder: URL, branch: String) async throws -> Bool {
        if FileManager.default.fileExists(atPath: folder.path) { return false }
        try FileManager.default.createDirectory(at: folder.deletingLastPathComponent(), withIntermediateDirectories: true)
        // Git masih mencatat folder yang dihapus dari luar Nail.
        try? await repo.removeWorktree(folder)
        try? FileManager.default.removeItem(at: folder.appendingPathExtension("siap"))
        try await repo.addWorktree(folder, branch: branch)
        return true
    }

    private func openJobFolder(_ job: Job, _ git: JobGit, _ profile: ProjectProfile) async throws {
        if try await ensureWorktree(jobFolder(job), branch: git.branch) { copyFiles(profile, into: jobFolder(job)) }
    }

    /// Membuang sisa penggabungan yang terputus. Folder ini hanya dipakai Nail.
    private func clearJobFolder(_ job: Job, _ git: JobGit, _ excluded: [String]) async throws {
        let folder = jobFolder(job)
        let isMerging = try await repo.isMerging(folder), leftovers = try await dirty(folder, excluded)
        if isMerging || !leftovers.isEmpty {
            try await repo.reset(folder, to: git.branch, keepingAs: git.branch, excluding: excluded)
        }
    }

    private func removeTicketFolder(_ id: String, _ job: Job) async {
        let folder = self.folder(id, job)
        guard FileManager.default.fileExists(atPath: folder.path) else { return }
        try? await repo.removeWorktree(folder)
        try? FileManager.default.removeItem(at: folder.appendingPathExtension("siap"))
    }

    private func saveLeftovers(_ folder: URL, ticket: Ticket, excluded: [String]) async throws {
        guard FileManager.default.fileExists(atPath: folder.path) else { return }
        _ = try await repo.commit(folder, message: "\(ticket.id) \(ticket.title): belum selesai", excluding: excluded)
    }

    private func dirty(_ folder: URL, _ excluded: [String]) async throws -> [FileChange] {
        try await repo.uncommitted(at: folder).filter { item in
            !excluded.contains { item.path == $0 || item.path.hasPrefix($0 + "/") }
        }
    }

    private func discard(_ changes: [FileChange], in folder: URL) async throws {
        guard !changes.isEmpty else { return }
        try await repo.restore(changes.map(\.path), to: repo.head(of: folder), in: folder)
    }

    // MARK: File

    private func jobFolder(_ job: Job) -> URL { worktrees.appendingPathComponent(job.id.uuidString).appendingPathComponent("pekerjaan") }

    private func folder(_ ticketID: String, _ job: Job) -> URL {
        worktrees.appendingPathComponent(job.id.uuidString).appendingPathComponent(Self.safe(ticketID))
    }

    /// Id ticket berasal dari agent, jadi tidak boleh dipakai langsung sebagai nama folder.
    private static func safe(_ ticketID: String) -> String { slug(ticketID, or: "ticket").uppercased() }

    /// Tidak pernah masuk commit: salinan milik pemilik, dokumen Nail, dan setelan yang mengatur agent.
    private static func excluded(_ profile: ProjectProfile) -> [String] { profile.copiedFiles + ["docs/ai", ".claude"] }

    /// Hanya ke worktree yang baru dibuat, sebelum agent sempat menaruh symlink di dalamnya.
    private func copyFiles(_ profile: ProjectProfile, into folder: URL) {
        for path in profile.copiedFiles where profile.issue(copying: path, in: root) == nil {
            let target = folder.appendingPathComponent(path)
            guard !FileManager.default.fileExists(atPath: target.path) else { continue }
            try? FileManager.default.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? FileManager.default.copyItem(at: root.appendingPathComponent(path).resolvingSymlinksInPath(), to: target)
        }
    }

    /// Dokumen baru yang tidak diminta ticket.
    private static func isStray(_ item: FileChange, ticket: Ticket, profile: ProjectProfile) -> Bool {
        let name = (item.path as NSString).lastPathComponent, lower = name.lowercased()
        guard item.kind == .added, !item.isSymlink, lower.hasSuffix(".md") || lower.hasSuffix(".txt") else { return false }
        let usual = ["readme", "changelog", "license", "agents.md", "claude.md", "requirements", "constraints", "cmakelists.txt", "robots.txt"]
        guard !usual.contains(where: lower.hasPrefix), !profile.isTestFile(item.path) else { return false }
        return !([ticket.title, ticket.body] + ticket.doneWhen).contains { $0.localizedCaseInsensitiveContains(name) }
    }

    /// Nama barunya di `docs/ai/inbox`, atau nil kalau tidak bisa dipindahkan dan dibiarkan di ticket.
    private func moveToInbox(_ path: String, from folder: URL, ticket: String) -> String? {
        let source = folder.appendingPathComponent(path), inbox = root.appendingPathComponent("docs/ai/inbox")
        let name = "\(Self.safe(ticket))-\((path as NSString).lastPathComponent)" as NSString
        var free = name as String, number = 2
        while FileManager.default.fileExists(atPath: inbox.appendingPathComponent(free).path) {
            free = "\(name.deletingPathExtension)-\(number).\(name.pathExtension)"
            number += 1
        }
        do {
            try FileManager.default.createDirectory(at: inbox, withIntermediateDirectories: true)
            try FileManager.default.moveItem(at: source, to: inbox.appendingPathComponent(free))
            return free
        } catch { return nil }
    }

    // MARK: Batas dan lingkungan

    private func limits(_ folder: URL, _ profile: ProjectProfile) -> SandboxLimits {
        try? FileManager.default.createDirectory(at: cache, withIntermediateDirectories: true)
        return SandboxLimits(worktree: folder, gitDirectory: root.appendingPathComponent(".git"), cache: cache,
                      toolFolders: profile.toolFolders.map { URL(fileURLWithPath: $0) }, sites: profile.sites)
    }

    /// Hanya yang boleh dibaca kode project. App yang dibuka dari Finder tidak memiliki PATH terminal, jadi tempat umum ditambahkan.
    private func environment(_ profile: ProjectProfile, port: Int = freePort()) -> [String: String] {
        let own = ProcessInfo.processInfo.environment
        var path: [String] = []
        for item in profile.toolFolders.flatMap({ ["\($0)/bin", $0] }) + (own["PATH"] ?? "").split(separator: ":").map(String.init)
            + ["/opt/homebrew/bin", "/usr/local/bin", "/usr/bin", "/bin", "/usr/sbin", "/sbin"] where !path.contains(item) {
            path.append(item)
        }
        var result = ["PATH": path.joined(separator: ":"), "LANG": own["LANG"] ?? "en_US.UTF-8", "PORT": "\(port)"]
        result["DEVELOPER_DIR"] = own["DEVELOPER_DIR"]
        return result
    }

    private static func shortened(_ diff: String) -> String {
        let limit = 200_000
        guard diff.utf8.count > limit else { return diff }
        return String(decoding: diff.utf8.prefix(limit), as: UTF8.self) + "\n\n(Dipotong karena terlalu panjang. Baca file lainnya langsung di folder ini.)"
    }

    /// Tanpa warna dan perintah layar terminal.
    private static func plain(_ text: String) -> String {
        text.replacingOccurrences(of: "\u{1B}\\[[0-9;?]*[ -/]*[@-~]", with: "", options: .regularExpression)
    }

    private static func address(in line: String) -> URL? {
        guard let range = line.range(of: #"https?://(localhost|127\.0\.0\.1|0\.0\.0\.0|\[::1?\]):[0-9]+[^\s"'<>)]*"#, options: .regularExpression) else { return nil }
        return URL(string: line[range].replacingOccurrences(of: "0.0.0.0", with: "localhost").replacingOccurrences(of: "[::]", with: "localhost"))
    }

    // MARK: Port

    private static func withLocalSocket<T>(port: Int, _ body: (Int32, UnsafeMutablePointer<sockaddr>, socklen_t) -> T) -> T? {
        let descriptor = socket(AF_INET, SOCK_STREAM, 0)
        guard descriptor >= 0 else { return nil }
        defer { close(descriptor) }
        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = in_port_t(port).bigEndian
        address.sin_addr.s_addr = inet_addr("127.0.0.1")
        return withUnsafeMutablePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { body(descriptor, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) }
        }
    }

    private static func freePort() -> Int {
        let port = withLocalSocket(port: 0) { descriptor, address, size -> Int in
            var size = size
            guard bind(descriptor, address, size) == 0, getsockname(descriptor, address, &size) == 0 else { return 0 }
            return address.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { Int(in_port_t(bigEndian: $0.pointee.sin_port)) }
        } ?? 0
        return port > 0 ? port : 4173
    }

    private static func answers(_ port: Int) -> Bool {
        // `localhost` bisa berarti IPv4 atau IPv6, dan banyak server hanya mendengarkan salah satunya.
        var hints = addrinfo(), found: UnsafeMutablePointer<addrinfo>?
        hints.ai_socktype = SOCK_STREAM
        guard getaddrinfo("localhost", "\(port)", &hints, &found) == 0 else { return false }
        defer { freeaddrinfo(found) }
        var next = found
        while let item = next?.pointee {
            next = item.ai_next
            let descriptor = socket(item.ai_family, SOCK_STREAM, 0)
            guard descriptor >= 0 else { continue }
            defer { close(descriptor) }
            if connect(descriptor, item.ai_addr, item.ai_addrlen) == 0 { return true }
        }
        return false
    }
}

/// Antrean bersama untuk semua pekerjaan di project yang sama.
private final class Queues: @unchecked Sendable {
    static let shared = Queues()
    private let lock = NSLock()
    private var queues: [String: AgentSlots] = [:]

    func queue(_ kind: String, _ root: URL) -> AgentSlots {
        lock.withLock {
            let key = "\(kind):\(root.resolvingSymlinksInPath().path)"
            if let queue = queues[key] { return queue }
            let queue = AgentSlots(limit: 1)
            queues[key] = queue
            return queue
        }
    }
}
#endif
