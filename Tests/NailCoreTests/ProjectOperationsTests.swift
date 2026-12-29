#if os(macOS)
import Foundation
import Testing
@testable import NailCore

/// "Agent" di sini hanya menulis file langsung ke worktree-nya.
@Suite(.serialized) struct ProjectOperationsTests {
    private final class Box: @unchecked Sendable {
        private let lock = NSLock()
        private var value: ProjectProfile
        private var running: [ProcessMark] = []
        init(_ value: ProjectProfile) { self.value = value }
        var profile: ProjectProfile { get { lock.withLock { value } } set { lock.withLock { value = newValue } } }
        var marks: [ProcessMark] { lock.withLock { running } }
        func note(_ mark: ProcessMark, _ isRunning: Bool) {
            lock.withLock { if isRunning { running.append(mark) } else { running.removeAll { $0 == mark } } }
        }
    }

    /// Satu pekerjaan dengan catatan git yang dibawa dari langkah ke langkah, seperti yang dilakukan JobRunner.
    private struct Work {
        let repo: TestRepo
        let box: Box
        let ops: ProjectOperations
        var job: Job

        init(_ repo: TestRepo, _ tickets: [Ticket], _ profile: ProjectProfile = ProjectProfile(), title: String = "Catat penjualan!") async throws {
            self.repo = repo
            let box = Box(profile)
            self.box = box
            ops = ProjectOperations(root: repo.root, worktrees: repo.base.appendingPathComponent("kerja"), cache: repo.base.appendingPathComponent("c"),
                                    profile: { box.profile }, saveProfile: { box.profile = $0 }, remember: { box.note($0, $1) })
            job = Job(project: "uji", title: title, request: "x", workflow: Workflow.builtIns[0], folder: repo.root.path)
            _ = job.apply(.start)
            for id in ["brainstorm", "grill"] { _ = job.apply(.conversationAccepted(stageID: id, draft: "x")) }
            _ = job.apply(.documentReady(stageID: "spec", text: "x"))
            _ = job.apply(.approved(stageID: "spec"))
            _ = job.apply(.skipped(stageID: "desain-ui"))
            _ = job.apply(.ticketsProposed(tickets, specPoints: []))
            _ = job.apply(.approved(stageID: "ticket"))
            let git = try #require(try await ops.prepare(job).get())
            _ = job.apply(.gitPrepared(git))
        }

        func ticket(_ id: String) -> Ticket { job.tickets.first { $0.id == id }! }
        func folder(_ id: String) -> URL { repo.base.appendingPathComponent("kerja/\(job.id.uuidString)/\(id)") }

        @discardableResult
        mutating func open(_ id: String, _ stage: String = "develop", _ mode: TurnMode = .start) async throws -> Workplace {
            let (git, place) = try #require(try await ops.openTurn(ticket(id), stage: job.stage(stage)!, job: job, mode: mode).get())
            _ = job.apply(.ticketRecorded(ticketID: id, git: git))
            _ = job.apply(.ticketStarted(ticketID: id, stageID: stage))
            return place
        }

        @discardableResult
        mutating func close(_ id: String, _ stage: String = "develop") async throws -> TurnResult {
            let result = try #require(try await ops.closeTurn(ticket(id), stage: job.stage(stage)!, job: job).get())
            _ = job.apply(.ticketRecorded(ticketID: id, git: result.git, changes: result.changes))
            _ = job.apply(job.stage(stage)!.kind == .work ? .workFinished(ticketID: id, stageID: stage)
                          : .checkFinished(ticketID: id, stageID: stage, passed: true, findings: []))
            return result
        }

        /// Dari Develop sampai siap digabung.
        mutating func develop(_ id: String, _ files: [String: String], mode: TurnMode = .start) async throws {
            try await open(id, "develop", mode)
            for (path, text) in files { try repo.write(path, text, in: folder(id)) }
            try await close(id)
            for stage in ["test", "review"] {
                try await open(id, stage)
                try await close(id, stage)
            }
        }

        mutating func merge(_ id: String) async -> TicketMerge {
            let result = await ops.mergeTicket(id, job: job)
            switch result {
            case .merged: _ = job.apply(.ticketMerged(ticketID: id))
            case .conflicted: _ = job.apply(.ticketConflicted(ticketID: id))
            case .failed(let text): _ = job.apply(.ticketMergeFailed(ticketID: id, text))
            }
            return result
        }

        mutating func readyToMerge() {
            _ = job.apply(.combinedTestsFinished(CombinedTests(passed: true, summary: "")))
            _ = job.apply(.approved(stageID: "coba"))
            _ = job.apply(.skipped(stageID: "catat"))
            _ = job.apply(.mergeConfirmed)
        }
    }

    private static let one = [Ticket(id: "T01", title: "Satu")]
    private static let two = [Ticket(id: "T01", title: "Satu"), Ticket(id: "T02", title: "Dua")]
    private static let nodeLike = ProjectProfile(testPatterns: ["tests/**"])

    private func snapshot(_ repo: TestRepo) throws -> [String: Data] {
        let names = try repo.listing(repo.root).filter { !$0.hasPrefix(".git") }
        return Dictionary(uniqueKeysWithValues: names.map { ($0, (try? Data(contentsOf: repo.root.appendingPathComponent($0))) ?? Data()) })
    }

    // MARK: Ticket

    @Test func twoTicketsMergeWithoutTouchingTheProject() async throws {
        try await withRepo { repo in
            try repo.write("belum.txt", "milik pemilik")
            let before = try snapshot(repo), head = try await repo.nail.head("main")
            var work = try await Work(repo, Self.two)
            #expect(work.job.git?.target == "main" && work.job.git?.branch == "nail/catat-penjualan")
            try await work.develop("T01", ["b.js": "b"])
            try await work.develop("T02", ["src/c.js": "c"])
            #expect(work.ticket("T02").changes?.map(\.path) == ["src/c.js"])
            #expect(await work.merge("T01") == .merged)
            #expect(await work.merge("T02") == .merged)
            #expect(!FileManager.default.fileExists(atPath: work.folder("T01").path))
            #expect(try snapshot(repo) == before)
            #expect(try await repo.nail.head("main") == head)

            work.readyToMerge()
            guard case .stopped(let reason) = await work.ops.mergeToMain(job: work.job) else { Issue.record("harusnya terhalang"); return }
            #expect(reason.contains("belum.txt"))
            #expect(try snapshot(repo) == before)
            try FileManager.default.removeItem(at: repo.root.appendingPathComponent("belum.txt"))
            #expect(await work.ops.mergeToMain(job: work.job) == .merged)
            #expect(try repo.read("b.js") == "b" && repo.read("src/c.js") == "c")
            // Tidak ada branch atau folder yang tertinggal.
            #expect(try await repo.git("branch", "--format=%(refname:short)") == "main\n")
            #expect(try repo.listing(repo.base.appendingPathComponent("kerja")).isEmpty)
        }
    }

    @Test func dependentTicketStartsFromMergedWork() async throws {
        try await withRepo { repo in
            var work = try await Work(repo, [Ticket(id: "T01", title: "Satu"), Ticket(id: "T02", title: "Dua", dependsOn: ["T01"])])
            try await work.develop("T01", ["b.js": "b"])
            _ = await work.merge("T01")
            try await work.open("T02")
            #expect(try repo.read("b.js", in: work.folder("T02")) == "b")
        }
    }

    @Test func copiedSecretsAreNeverCommitted() async throws {
        try await withRepo { repo in
            try repo.write(".env", "KUNCI=1")
            var work = try await Work(repo, Self.one, ProjectProfile(copiedFiles: [".env"]))
            try await work.open("T01")
            #expect(try repo.read(".env", in: work.folder("T01")) == "KUNCI=1")
            try repo.write("b.js", "b", in: work.folder("T01"))
            try repo.write(".claude/settings.json", "{}", in: work.folder("T01"))
            let result = try await work.close("T01")
            #expect(result.changes.map(\.path) == ["b.js"])
            try await work.open("T01", "develop", .restart)
            #expect(try repo.read(".env", in: work.folder("T01")) == "KUNCI=1")
            #expect(try await !repo.reachableContents().contains("KUNCI"))
        }
    }

    @Test func newNotesGoToTheInbox() async throws {
        try await withRepo { repo in
            var work = try await Work(repo, [Ticket(id: "T01", title: "Satu", body: "Tulis panduan.md")])
            try await work.open("T01")
            for name in ["catatan.md", "README.md", "panduan.md", "requirements.txt", "tests/data.txt"] { try repo.write(name, name, in: work.folder("T01")) }
            let result = try await work.close("T01")
            #expect(Set(result.changes.map(\.path)) == ["README.md", "panduan.md", "requirements.txt", "tests/data.txt"])
            #expect(try repo.read("docs/ai/inbox/T01-catatan.md") == "catatan.md")
            #expect(result.notes.count == 1)
            // Nama yang sama tidak menimpa yang lama.
            try await work.open("T01", "develop", .resume)
            try repo.write("catatan.md", "kedua", in: work.folder("T01"))
            try await work.close("T01")
            #expect(try repo.read("docs/ai/inbox/T01-catatan.md") == "catatan.md" && repo.read("docs/ai/inbox/T01-catatan-2.md") == "kedua")
        }
    }

    @Test func symlinksAreNotFollowed() async throws {
        try await withRepo { repo in
            let secret = repo.base.appendingPathComponent("rahasia.txt")
            try Data("RAHASIA".utf8).write(to: secret)
            var work = try await Work(repo, Self.one)
            try await work.open("T01")
            try FileManager.default.createSymbolicLink(at: work.folder("T01").appendingPathComponent("rahasia.md"), withDestinationURL: secret)
            try await work.close("T01")
            #expect(!repo.exists("docs/ai/inbox"))
            #expect(try await !repo.reachableContents().contains("RAHASIA"))
        }
    }

    @Test func testerCannotChangeProductCode() async throws {
        try await withRepo { repo in
            var work = try await Work(repo, Self.one, Self.nodeLike)
            try await work.open("T01")
            try repo.write("src/a.js", "asli", in: work.folder("T01"))
            try await work.close("T01")
            let place = try await work.open("T01", "test")
            #expect(place.changes.contains("+asli"))
            try repo.write("src/a.js", "diakali", in: work.folder("T01"))
            try repo.write("src/baru.js", "x", in: work.folder("T01"))
            try repo.write("tests/a.test.js", "tes", in: work.folder("T01"))
            let result = try await work.close("T01", "test")
            #expect(try repo.read("src/a.js", in: work.folder("T01")) == "asli")
            #expect(result.changes.map(\.path) == ["src/a.js", "tests/a.test.js"])
            #expect(result.notes.first?.contains("src/a.js, src/baru.js") == true)
        }
    }

    // MARK: Bentrok dan mengulang

    @Test func conflictIsHandedBackOnce() async throws {
        try await withRepo { repo in
            var work = try await Work(repo, Self.two)
            try await work.develop("T01", ["a.txt": "satu\n"])
            try await work.develop("T02", ["a.txt": "dua\n"])
            _ = await work.merge("T01")
            #expect(await work.merge("T02") == .conflicted)
            #expect(work.ticket("T02").hasRetriedConflict)

            let place = try await work.open("T02", "develop", .resume)
            #expect(try repo.read("a.txt", in: work.folder("T02")).contains("<<<<<<<"))
            #expect(place.notes.count == 1)
            // Tanda yang tersisa menghentikan giliran, tanpa menyebut nama filenya.
            guard case .failure(.other(let reason)) = await work.ops.closeTurn(work.ticket("T02"), stage: work.job.stage("develop")!, job: work.job)
            else { Issue.record("harusnya gagal"); return }
            #expect(reason.contains("1 file") && !reason.contains("a.txt"))

            try repo.write("a.txt", "satu dan dua\n", in: work.folder("T02"))
            let result = try await work.close("T02")
            #expect(result.didChange && result.changes.map(\.path) == ["a.txt"])
            #expect(await work.merge("T02") == .merged)
            #expect(try repo.read("a.txt", in: work.folder("pekerjaan")) == "satu dan dua\n")
        }
    }

    @Test func restartGoesBackAndKeepsABackup() async throws {
        try await withRepo { repo in
            var work = try await Work(repo, Self.one)
            try await work.open("T01")
            try repo.write("b.js", "setengah", in: work.folder("T01"))
            try await work.open("T01", "develop", .resume)
            #expect(try repo.read("b.js", in: work.folder("T01")) == "setengah")
            try await work.open("T01", "develop", .restart)
            #expect(!repo.exists("b.js", in: work.folder("T01")))
            #expect(try await repo.git("show", "refs/nail/cadangan/nail/catat-penjualan-T01:b.js") == "setengah")
            #expect(try await work.close("T01").didChange == false)
        }
    }

    // MARK: Perintah

    @Test func failingTestsReportTheirOutput() async throws {
        try await withRepo { repo in
            var work = try await Work(repo, Self.one, ProjectProfile(test: "echo \"baris rahasia $PORT\"; echo sisa > laporan.json; exit 3"))
            try await work.open("T01")
            let run = try #require(await work.ops.runTests(work.ticket("T01"), job: work.job))
            #expect(!run.passed && run.output.range(of: "baris rahasia [0-9]+", options: .regularExpression) != nil)
            // Yang ditinggalkan tes tidak ikut ke commit berikutnya.
            #expect(!repo.exists("laporan.json", in: work.folder("T01")))
            let combined = await work.ops.runCombinedTests(job: work.job)
            #expect(!combined.passed && !combined.summary.contains("rahasia") && combined.output?.contains("rahasia") == true)
            work.box.profile = ProjectProfile()
            #expect(await work.ops.runTests(work.ticket("T01"), job: work.job) == TestRun(command: nil, passed: true, output: ""))
            #expect(work.box.marks.isEmpty)
        }
    }

    @Test func setupRunsOncePerWorktree() async throws {
        try await withRepo { repo in
            let command = "echo x >> \"$npm_config_cache.log\"; echo kunci > lock.json"
            var work = try await Work(repo, Self.one, ProjectProfile(setup: command))
            let log = repo.base.appendingPathComponent("c/npm.log")
            try await work.open("T01")
            try repo.write("b.js", "b", in: work.folder("T01"))
            let result = try await work.close("T01")
            try await work.open("T01", "test")
            #expect(try String(contentsOf: log, encoding: .utf8) == "x\n")
            #expect(result.changes.map(\.path) == ["b.js"])

            work.box.profile.setup = "exit 1"
            guard case .failure(let failure) = await work.ops.openTurn(work.ticket("T01"), stage: work.job.stage("review")!, job: work.job, mode: .start)
            else { Issue.record("harusnya gagal"); return }
            #expect(failure.message(agent: .claude).hasPrefix("Perintah pasang gagal"))
        }
    }

    @Test func profileCanBeTriedWithoutAJob() async throws {
        try await withRepo { repo in
            let work = try await Work(repo, Self.one)
            let before = try await repo.git("branch"), files = try snapshot(repo)
            let result = await work.ops.tryProfile(ProjectProfile(setup: "echo siap", test: "cat a.txt; exit 1"))
            #expect(result.setup?.passed == true && result.tests?.passed == false && result.tests?.output.contains("awal") == true)
            #expect(try await repo.git("branch") == before)
            #expect(try snapshot(repo) == files)
        }
    }

    @Test func interruptedTrialsAreRemoved() async throws {
        try await withRepo { repo in
            let work = try await Work(repo, Self.one), before = try await repo.git("branch")
            let trial = work.folder("T01").deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("coba-0123abcd")
            // Branch pemilik dengan nama serupa tidak memiliki folder di tempat Nail.
            try await repo.git("branch", "nail/coba-ffffffff")
            try await repo.git("worktree", "add", "-q", "-b", "nail/coba-0123abcd", trial.path)
            await work.ops.removeTrials()
            #expect(!FileManager.default.fileExists(atPath: trial.path))
            try await repo.git("branch", "-d", "nail/coba-ffffffff")
            #expect(try await repo.git("branch") == before)
        }
    }

    @Test func allowedSiteIsSaved() async throws {
        try await withRepo { repo in
            let work = try await Work(repo, Self.one)
            await work.ops.allow(site: "pub.dev")
            await work.ops.allow(site: "*.dev")
            #expect(work.box.profile.sites == ["pub.dev"])
        }
    }

    @Test func launchedAppStopsWithItsChildren() async throws {
        try await withRepo { repo in
            let server = "/usr/bin/python3 -c 'import os,time; print(\"Local: http://0.0.0.0:\" + os.environ[\"PORT\"] + \"/\", flush=True); time.sleep(60)' & wait"
            let work = try await Work(repo, Self.one, ProjectProfile(run: server))
            let app = try await work.ops.launch(work.job).get()
            var address: URL?
            for await url in app.address { address = url }
            #expect(address?.host == "localhost" && address?.port != nil)
            let mark = try #require(work.box.marks.first)
            app.stop()
            for await _ in app.lines {}
            #expect(kill(mark.pid, 0) != 0)
            for _ in 0..<200 where !work.box.marks.isEmpty { try await Task.sleep(for: .milliseconds(10)) }
            #expect(work.box.marks.isEmpty)
        }
    }

    /// Server Node di `localhost` sering hanya mendengarkan IPv6 dan tidak menyebut alamatnya.
    @Test(arguments: [("AF_INET6", "::1"), ("AF_INET", "127.0.0.1")]) func quietServerIsFound(_ family: String, _ host: String) async throws {
        try await withRepo { repo in
            let server = "/usr/bin/python3 -c 'import os,socket,time; s=socket.socket(socket.\(family)); s.bind((\"\(host)\", int(os.environ[\"PORT\"]))); s.listen(); time.sleep(60)'"
            let work = try await Work(repo, Self.one, ProjectProfile(run: server))
            let app = try await work.ops.launch(work.job).get()
            defer { app.stop() }
            var address: URL?
            for await url in app.address { address = url }
            #expect(address?.host == "localhost")
        }
    }

    // MARK: Penggabungan akhir

    @Test func targetThatMovedIsMergedAndTestedFirst() async throws {
        try await withRepo { repo in
            var work = try await Work(repo, Self.one, ProjectProfile(test: "test -f b.js && test -f pemilik.txt"))
            try await work.develop("T01", ["b.js": "b"])
            _ = await work.merge("T01")
            try repo.write("pemilik.txt", "x")
            try await repo.git("add", "pemilik.txt")
            try await repo.git("commit", "-qm", "pemilik")
            work.readyToMerge()
            #expect(await work.ops.mergeToMain(job: work.job) == .merged)
            #expect(try repo.read("b.js") == "b" && repo.read("pemilik.txt") == "x")
        }
    }

    @Test func movedTargetThatBreaksTestsStops() async throws {
        try await withRepo { repo in
            var work = try await Work(repo, Self.one, ProjectProfile(test: "! test -f pemilik.txt"))
            try await work.develop("T01", ["b.js": "b"])
            _ = await work.merge("T01")
            try repo.write("pemilik.txt", "x")
            try await repo.git("add", "pemilik.txt")
            try await repo.git("commit", "-qm", "pemilik")
            let head = try await repo.nail.head("main")
            work.readyToMerge()
            guard case .testsFailed(let tests) = await work.ops.mergeToMain(job: work.job) else { Issue.record("harusnya gagal"); return }
            #expect(!tests.passed)
            #expect(try await repo.nail.head("main") == head)
            #expect(!repo.exists("b.js"))
        }
    }

    @Test func conflictWithTheTargetIsSolvedInATicket() async throws {
        try await withRepo { repo in
            var work = try await Work(repo, Self.one)
            try await work.develop("T01", ["a.txt": "nail\n"])
            _ = await work.merge("T01")
            try repo.write("a.txt", "pemilik\n")
            try await repo.git("commit", "-qam", "pemilik")
            work.readyToMerge()
            #expect(await work.ops.mergeToMain(job: work.job) == .conflicted)
            #expect(try repo.read("a.txt") == "pemilik\n")
            _ = work.job.apply(.mergeConflicted)
            try await work.open("T02")
            #expect(try repo.read("a.txt", in: work.folder("T02")).contains("<<<<<<<"))
            try repo.write("a.txt", "keduanya\n", in: work.folder("T02"))
            try await work.close("T02")
            #expect(await work.merge("T02") == .merged)
            work.readyToMerge()
            #expect(await work.ops.mergeToMain(job: work.job) == .merged)
            #expect(try repo.read("a.txt") == "keduanya\n")
        }
    }

    @Test func wrongBranchStopsTheMerge() async throws {
        try await withRepo { repo in
            var work = try await Work(repo, Self.one)
            try await work.develop("T01", ["b.js": "b"])
            _ = await work.merge("T01")
            try await repo.git("checkout", "-qb", "lain")
            work.readyToMerge()
            guard case .stopped(let reason) = await work.ops.mergeToMain(job: work.job) else { Issue.record("harusnya terhalang"); return }
            #expect(reason.contains("lain") && reason.contains("main") && !repo.exists("b.js"))
        }
    }

    // MARK: Setelah mati

    @Test func recoveryNoticesFinishedMerges() async throws {
        try await withRepo { repo in
            var work = try await Work(repo, Self.two)
            try await work.develop("T01", ["b.js": "b"])
            #expect(await work.ops.recover(work.job).isEmpty)
            // Mati setelah git selesai, sebelum JobRunner mencatatnya.
            #expect(await work.ops.mergeTicket("T01", job: work.job) == .merged)
            #expect(await work.ops.recover(work.job) == [.ticketMerged("T01")])
            _ = work.job.apply(.ticketMerged(ticketID: "T01"))
            _ = work.job.apply(.ticketCancelled(ticketID: "T02"))
            work.readyToMerge()
            #expect(work.job.phase == .merging)
            #expect(await work.ops.recover(work.job).isEmpty)
            #expect(await work.ops.mergeToMain(job: work.job) == .merged)
            #expect(await work.ops.recover(work.job) == [.mergedToMain])
        }
    }

    @Test func halfMergedWorktreeIsCleanedUp() async throws {
        try await withRepo { repo in
            var work = try await Work(repo, Self.two)
            try await work.develop("T01", ["a.txt": "satu\n"])
            try await work.develop("T02", ["b.js": "b"])
            // Mati di tengah penggabungan yang belum di-commit.
            try await repo.git("merge", "-q", "--no-commit", "--no-ff", "nail/catat-penjualan-T01", in: work.folder("pekerjaan"))
            #expect(await work.merge("T02") == .merged)
            #expect(try repo.read("a.txt", in: work.folder("pekerjaan")) == "awal\n")
            #expect(await work.merge("T01") == .merged)
            #expect(try repo.read("a.txt", in: work.folder("pekerjaan")) == "satu\n")
        }
    }

    @Test func jobsWithTheSameNameStayApart() async throws {
        try await withRepo { repo in
            let first = try await Work(repo, Self.one), second = try await Work(repo, Self.one)
            #expect(first.job.git?.branch == "nail/catat-penjualan" && second.job.git?.branch == "nail/catat-penjualan-2")
        }
    }
}
#endif
