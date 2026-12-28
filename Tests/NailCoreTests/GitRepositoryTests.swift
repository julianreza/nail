import Foundation
import Testing
@testable import NailCore

/// Berurutan, karena puluhan git sekaligus mengganggu tes lain yang bergantung pada waktu.
@Suite(.serialized) struct GitRepositoryTests {
    /// `GIT_CONFIG_GLOBAL` tidak mencakup `~/.config/git/ignore` dan `attributes`.
    @Test func machineFilesAreNotRead() async throws {
        try await withRepo { repo in
            let attributes = try await repo.git("var", "GIT_ATTR_GLOBAL")
            #expect(attributes.hasPrefix(repo.base.path))
        }
    }

    // MARK: Syarat folder

    @Test func problemsAreNamed() async throws {
        try await withRepo { repo in
            let plain = repo.base.appendingPathComponent("biasa")
            try FileManager.default.createDirectory(at: plain, withIntermediateDirectories: true)
            #expect(await GitRepository.issue(at: plain) == .notARepository)
            #expect(await GitRepository.issue(at: repo.base.appendingPathComponent("tidak ada")) == .notARepository)
            try await repo.git("init", "-q", "-b", "main", in: plain)
            #expect(await GitRepository.issue(at: plain) == .noCommit)

            #expect(await GitRepository.issue(at: repo.root) == nil)
            try repo.write("sub/b.txt", "b")
            #expect(await GitRepository.issue(at: repo.root.appendingPathComponent("sub")) == .notTheRoot)

            try await repo.git("checkout", "-q", "--detach")
            #expect(await GitRepository.issue(at: repo.root) == .detached)
            await #expect(throws: GitIssue.detached) { try await repo.nail.currentBranch() }
            try await repo.git("checkout", "-q", "main")

            let head = try await repo.nail.head("HEAD")
            try await repo.git("update-index", "--add", "--cacheinfo", "160000,\(head),modul")
            try await repo.git("commit", "-qm", "modul")
            #expect(await GitRepository.issue(at: repo.root) == .hasSubmodules)
        }
    }

    @Test func messagesArePlain() {
        for issue in [GitIssue.notARepository, .notTheRoot, .noCommit, .detached, .hasSubmodules] {
            #expect(issue.message.hasSuffix("."))
            #expect(!issue.message.contains("/"))
        }
    }

    // MARK: Commit pertama

    @Test func firstCommitIsShownBeforeItIsMade() async throws {
        try await withRepo { repo in
            let folder = repo.base.appendingPathComponent("baru é")
            try repo.write(".gitignore", "rahasia\n", in: folder)
            try repo.write("rahasia", "x", in: folder)
            try repo.write("-n.txt", "x", in: folder)
            try repo.write("isi/catatan é.txt", "x", in: folder)
            let before = try repo.listing(folder)

            let files = try await GitRepository.filesForFirstCommit(at: folder)
            #expect(Set(files) == [".gitignore", "-n.txt", "isi/catatan é.txt"])
            #expect(try repo.listing(folder) == before)

            try await GitRepository.prepare(at: folder)
            #expect(await GitRepository.issue(at: folder) == nil)
            let nail = GitRepository(root: folder)
            #expect(try await nail.currentBranch() == "main")
            #expect(try await repo.git("ls-files", "-z", in: folder).split(separator: "\0").count == 3)
            // Yang sudah siap tidak mendapat commit lagi.
            let head = try await nail.head("HEAD")
            try repo.write("lagi.txt", "x", in: folder)
            try await GitRepository.prepare(at: folder)
            #expect(try await nail.head("HEAD") == head)
        }
    }

    @Test func emptyFolderAndUnfinishedSetupCanBePrepared() async throws {
        try await withRepo { repo in
            let empty = repo.base.appendingPathComponent("kosong")
            try FileManager.default.createDirectory(at: empty, withIntermediateDirectories: true)
            #expect(try await GitRepository.filesForFirstCommit(at: empty) == [])
            try await GitRepository.prepare(at: empty)
            #expect(await GitRepository.issue(at: empty) == nil)

            let half = repo.base.appendingPathComponent("setengah")
            try repo.write("a.txt", "a", in: half)
            try repo.write("b.txt", "b", in: half)
            try await repo.git("init", "-q", "-b", "utama", in: half)
            try await repo.git("add", "a.txt", in: half)
            #expect(try await GitRepository.filesForFirstCommit(at: half) == ["a.txt", "b.txt"])
            try await GitRepository.prepare(at: half)
            #expect(try await GitRepository(root: half).currentBranch() == "utama")
        }
    }

    @Test func otherRepositoriesAreNotSwallowed() async throws {
        try await withRepo { repo in
            let outer = repo.base.appendingPathComponent("luar")
            try repo.write("dalam/a.txt", "a", in: outer)
            try await repo.git("init", "-q", in: outer.appendingPathComponent("dalam"))
            await #expect(throws: GitIssue.hasSubmodules) { try await GitRepository.prepare(at: outer) }
            #expect(!repo.exists(".git", in: outer))

            try repo.write("sub/b.txt", "b")
            await #expect(throws: GitIssue.notTheRoot) {
                try await GitRepository.prepare(at: repo.root.appendingPathComponent("sub"))
            }
        }
    }

    /// HEAD yang rusak bukan berarti belum ada commit: `prepare` akan memasukkan semua pekerjaan pemilik.
    @Test func damagedHeadIsNotAFirstCommit() async throws {
        try await withRepo { repo in
            try repo.write("a.txt", "belum di-commit\n")
            try repo.write("baru.txt", "baru")
            let healthy = try repo.read(".git/refs/heads/main")
            for (file, damage) in [("refs/heads/main", "rusak\n"), ("refs/heads/main", ""),
                                   ("refs/heads/main", String(repeating: "1", count: 40) + "\n"), ("HEAD", "rusak\n")] {
                try repo.write(".git/\(file)", damage)
                let before = try repo.listing(repo.root), index = try Data(contentsOf: repo.root.appendingPathComponent(".git/index"))
                #expect(await GitRepository.issue(at: repo.root) != .noCommit)
                await #expect(throws: GitFailure.self) { try await GitRepository.prepare(at: repo.root) }
                #expect(try repo.listing(repo.root) == before)
                #expect(try Data(contentsOf: repo.root.appendingPathComponent(".git/index")) == index)
                #expect(try repo.read(".git/\(file)") == damage)
                try repo.write(".git/refs/heads/main", healthy)
                try repo.write(".git/HEAD", "ref: refs/heads/main\n")
            }
            #expect(await GitRepository.issue(at: repo.root) == nil)
        }
    }

    // MARK: Program milik pemilik

    @Test func hooksNeverRun() async throws {
        try await withRepo { repo in
            let mark = repo.base.appendingPathComponent("hook-jalan")
            for name in ["pre-commit", "commit-msg", "post-commit", "post-merge", "post-checkout", "reference-transaction",
                         "post-index-change", "pre-merge-commit"] {
                try repo.write(".husky/\(name)", "#!/bin/sh\ntouch '\(mark.path)'\n")
                try FileManager.default.setAttributes([.posixPermissions: 0o755],
                                                      ofItemAtPath: repo.root.appendingPathComponent(".husky/\(name)").path)
            }
            try await repo.git("add", ".")
            try await repo.git("commit", "-qm", "hook")
            try await repo.git("config", "core.hooksPath", ".husky")
            // Sejak git 2.54 hook juga bisa ditulis di config, dan core.hooksPath tidak mematikannya.
            for event in ["pre-commit", "post-checkout", "post-merge", "reference-transaction"] {
                try await repo.git("-c", "core.hooksPath=/dev/null", "config", "--add", "hook.lint a=b.event", event)
            }
            try await repo.git("config", "hook.lint a=b.command", "touch '\(mark.path)' #")
            // Program lain yang bisa dijalankan git.
            for key in ["core.fsmonitor", "diff.external", "core.editor", "core.pager", "gpg.program", "diff.uji.textconv",
                        "diff.uji.command", "merge.uji.driver"] {
                try await repo.git("config", key, "touch '\(mark.path)'; false")
            }
            try await repo.git("config", "commit.gpgSign", "true")
            try FileManager.default.createDirectory(at: repo.root.appendingPathComponent(".git/info"), withIntermediateDirectories: true)
            try repo.write(".git/info/attributes", "*.txt diff=uji merge=uji\n")
            try? FileManager.default.removeItem(at: mark)

            let start = try await repo.nail.head("main")
            let one = try await repo.ticket("T01"), two = try await repo.ticket("T02")
            try repo.write("a.txt", "satu\n", in: one)
            try repo.write("a.txt", "dua\n", in: two)
            let first = try #require(try await repo.nail.commit(one, message: "satu", excluding: []))
            _ = try await repo.nail.commit(two, message: "dua", excluding: [])
            #expect(try await repo.nail.merge("T01", into: two, keepConflict: true) == .conflicted)
            #expect(try await repo.nail.conflictMarkers(in: two) == ["a.txt"])
            try await repo.nail.reset(two, to: start, keepingAs: "T02")
            #expect(try await repo.nail.diff(from: start, to: first, path: "a.txt").contains("+satu"))
            #expect(try await repo.nail.uncommitted(at: repo.root) == [])
            try await repo.nail.fastForward("main", to: "T01")
            #expect(try repo.read("a.txt") == "satu\n")
            try await repo.nail.removeWorktree(one)
            #expect(!FileManager.default.fileExists(atPath: mark.path))
        }
    }

    @Test func identityFallsBackOnlyWhenMissing() async throws {
        try await withRepo(identity: "") { repo in
            try repo.write("b.txt", "b")
            _ = try await repo.nail.commit(repo.root, message: "-m b", excluding: [])
            #expect(try await repo.git("log", "-1", "--format=%an <%ae> %cn <%ce> %s")
                    == "Nail <nail@localhost> Nail <nail@localhost> -m b\n")
            try await repo.git("config", "user.name", "Pemilik")
            try await repo.git("config", "user.email", "p@contoh.id")
            try repo.write("b.txt", "c")
            _ = try await repo.nail.commit(repo.root, message: "c", excluding: [])
            #expect(try await repo.git("log", "-1", "--format=%an <%ae> %cn <%ce>") == "Pemilik <p@contoh.id> Pemilik <p@contoh.id>\n")
        }
    }

    // MARK: Commit

    @Test func commitLeavesOutExcludedFiles() async throws {
        try await withRepo { repo in
            let folder = try await repo.ticket("T01")
            let start = try await repo.nail.head("T01")
            let excluded = ["docs/ai", ".claude", ".env", "node_modules", ""]
            // node_modules sekaligus diabaikan .gitignore: git add menolak pengecualian seperti itu.
            for name in ["docs/ai/a.md", ".claude/settings.json", ".env", "node_modules/x.js"] { try repo.write(name, "x", in: folder) }
            #expect(try await repo.nail.commit(folder, message: "kosong", excluding: excluded) == nil)
            try repo.write(".gitignore", "node_modules\n", in: folder)
            try repo.write("docs/b.md", "x", in: folder)
            // Sudah terlanjur di index.
            try await repo.git("add", ".env", in: folder)
            let commit = try #require(try await repo.nail.commit(folder, message: "isi", excluding: excluded))
            #expect(try await repo.nail.changes(from: start, to: commit).map(\.path) == [".gitignore", "docs/b.md"])
            #expect(repo.exists(".env", in: folder) && repo.exists("docs/ai/a.md", in: folder)
                    && repo.exists(".claude/settings.json", in: folder))
            #expect(try await repo.nail.commit(folder, message: "lagi", excluding: excluded) == nil)
            // Hanya folder project yang bersih dari docs/ai; sisanya tetap terlihat.
            #expect(try await repo.nail.uncommitted(at: folder).map(\.path) == [".claude/settings.json", ".env"])
        }
    }

    @Test func namesWithSpacesAndAccentsSurvive() async throws {
        try await withRepo { repo in
            let folder = try await repo.ticket("T01")
            let start = try await repo.nail.head("T01")
            let names = ["catatan harian é.txt", "-rf", ":(top)x", "bintang*.txt", "baris\nbaru.txt"]
            for name in names { try repo.write(name, "isi \(name)\n", in: folder) }
            #expect(try await repo.nail.uncommitted(at: folder).map(\.path).sorted() == names.sorted())
            let commit = try #require(try await repo.nail.commit(folder, message: "nama", excluding: []))
            #expect(try await repo.nail.changes(from: start, to: commit).map(\.path).sorted() == names.sorted())
            #expect(try await repo.nail.diff(from: start, to: commit, path: nil).contains("b/catatan harian é.txt"))
            for name in names {
                let diff = try await repo.nail.diff(from: start, to: commit, path: name)
                #expect(diff.components(separatedBy: "diff --git").count == 2)
            }
            try await repo.nail.restore(names, to: start, in: folder)
            #expect(names.allSatisfy { !repo.exists($0, in: folder) })
        }
    }

    @Test func kindsAndLinksAreReported() async throws {
        try await withRepo { repo in
            try repo.write("pindah.txt", String(repeating: "baris panjang\n", count: 20))
            try repo.write("hapus.txt", "x")
            try await repo.git("add", ".")
            try await repo.git("commit", "-qm", "dasar")
            let start = try await repo.nail.head("HEAD")
            try FileManager.default.moveItem(at: repo.root.appendingPathComponent("pindah.txt"),
                                             to: repo.root.appendingPathComponent("baru.txt"))
            try FileManager.default.removeItem(at: repo.root.appendingPathComponent("hapus.txt"))
            try repo.write("a.txt", "ubah\n")
            try FileManager.default.createSymbolicLink(atPath: repo.root.appendingPathComponent("tautan").path,
                                                       withDestinationPath: "/etc/hosts")
            let dirty = try await repo.nail.uncommitted(at: repo.root)
            #expect(Set(dirty) == [.init(path: "pindah.txt", kind: .deleted, isSymlink: false),
                                   .init(path: "hapus.txt", kind: .deleted, isSymlink: false),
                                   .init(path: "baru.txt", kind: .added, isSymlink: false),
                                   .init(path: "a.txt", kind: .modified, isSymlink: false),
                                   .init(path: "tautan", kind: .added, isSymlink: true)])
            let commit = try #require(try await repo.nail.commit(repo.root, message: "ubah", excluding: []))
            #expect(Set(try await repo.nail.changes(from: start, to: commit))
                    == [.init(path: "hapus.txt", kind: .deleted, isSymlink: false),
                        .init(path: "baru.txt", kind: .renamed, isSymlink: false),
                        .init(path: "a.txt", kind: .modified, isSymlink: false),
                        .init(path: "tautan", kind: .added, isSymlink: true)])
            #expect(try await repo.nail.diff(from: start, to: commit, path: "baru.txt").contains("rename from pindah.txt"))
            #expect(try await !repo.nail.diff(from: start, to: commit, path: "tautan").contains("localhost"))
        }
    }

    /// Daftar panjang tidak boleh terpotong, juga saat melebihi batas panjang argumen.
    @Test func longListsAreComplete() async throws {
        try await withRepo { repo in
            let start = try await repo.nail.head("HEAD")
            let names = (0..<2500).map { "\(String(repeating: "panjang", count: 20))/\($0)" }
            for name in names { try repo.write(name, "") }
            #expect(try await repo.nail.uncommitted(at: repo.root).count == names.count)
            let commit = try #require(try await repo.nail.commit(repo.root, message: "banyak", excluding: []))
            #expect(try await repo.nail.changes(from: start, to: commit).count == names.count)
        }
    }

    @Test func nestedRepositoriesAreRefused() async throws {
        try await withRepo { repo in
            let folder = try await repo.ticket("T01")
            try repo.write("a.txt", "ubah\n", in: folder)
            try repo.write("lain/x.txt", "x", in: folder)
            try await repo.git("init", "-q", in: folder.appendingPathComponent("lain"))
            let head = try await repo.nail.head("T01")
            await #expect(throws: GitFailure.self) { try await repo.nail.commit(folder, message: "x", excluding: []) }
            await #expect(throws: GitFailure.self) { try await repo.nail.reset(folder, to: head, keepingAs: "x") }
            #expect(try repo.read("a.txt", in: folder) == "ubah\n")
            #expect(try repo.read("lain/x.txt", in: folder) == "x")
            #expect(try await repo.nail.commit(folder, message: "x", excluding: ["lain"]) != nil)
        }
    }

    // MARK: Branch dan worktree

    @Test func branchNamesAreData() async throws {
        try await withRepo { repo in
            let head = try await repo.nail.head("HEAD")
            for name in ["-D", "a b", "@{-1}", "", "a..b", "HEAD"] {
                await #expect(throws: GitFailure.self) { try await repo.nail.createBranch(name, at: head) }
                await #expect(throws: GitFailure.self) { try await repo.nail.deleteBranch(name) }
            }
            await #expect(throws: GitFailure.self) { try await repo.nail.head("--all") }
            try await repo.nail.createBranch("nail/é-T01", at: "main")
            await #expect(throws: GitFailure.self) { try await repo.nail.createBranch("nail/é-T01", at: "main") }

            // Tag bernama sama dengan branch tidak boleh menggantikannya.
            try repo.write("a.txt", "maju\n")
            let next = try #require(try await repo.nail.commit(repo.root, message: "maju", excluding: []))
            try await repo.git("tag", "main", head)
            #expect(try await repo.nail.head("main") == next)
            #expect(try await repo.nail.currentBranch() == "main")
            #expect(try await repo.nail.contains(head, in: "main"))
            #expect(try await !repo.nail.contains(next, in: "nail/é-T01"))
            try await repo.nail.deleteBranch("nail/é-T01")
            await #expect(throws: GitFailure.self) { try await repo.nail.head("nail/é-T01") }
        }
    }

    @Test func unmergedBranchesAreKept() async throws {
        try await withRepo { repo in
            let folder = try await repo.ticket("T01")
            try repo.write("b.txt", "b", in: folder)
            _ = try await repo.nail.commit(folder, message: "b", excluding: [])
            try await repo.nail.removeWorktree(folder)
            #expect(!FileManager.default.fileExists(atPath: folder.path))
            await #expect(throws: GitFailure.self) { try await repo.nail.deleteBranch("T01") }
            try await repo.nail.fastForward("main", to: "T01")
            try await repo.nail.deleteBranch("T01")
        }
    }

    @Test func onlyOwnWorktreesAreTouched() async throws {
        try await withRepo { repo in
            await #expect(throws: GitFailure.self) { try await repo.nail.removeWorktree(repo.root) }
            await #expect(throws: GitFailure.self) { try await repo.nail.addWorktree(repo.base.appendingPathComponent("x"), branch: "tidak-ada") }
            // `.git` di worktree adalah file biasa yang bisa diganti agent.
            let folder = try await repo.ticket("T01")
            let start = try await repo.nail.head("T01")
            let evil = repo.base.appendingPathComponent("palsu")
            try FileManager.default.createDirectory(at: evil, withIntermediateDirectories: true)
            try await repo.git("init", "-q", in: evil)
            let original = try repo.read(".git", in: folder)
            try repo.write(".git", "gitdir: \(evil.path)/.git\n", in: folder)
            try repo.write("a.txt", "ubah\n", in: folder)
            await #expect(throws: GitFailure.self) { try await repo.nail.commit(folder, message: "x", excluding: []) }
            await #expect(throws: GitFailure.self) { try await repo.nail.uncommitted(at: folder) }
            // Tanpa `.git`, git mencari ke folder induk: di sini folder project sendiri.
            let inside = repo.root.appendingPathComponent("dalam")
            try repo.write("a.txt", "milik pemilik\n")
            try repo.write("x", "x", in: inside)
            await #expect(throws: GitFailure.self) { try await repo.nail.reset(inside, to: start, keepingAs: "x") }
            #expect(try repo.read("a.txt") == "milik pemilik\n")

            try repo.write(".git", original, in: folder)
            #expect(try await repo.nail.uncommitted(at: folder).map(\.path) == ["a.txt"])
            // Folder yang sudah hilang tetap bisa dicabut, lalu dibuat lagi.
            try FileManager.default.removeItem(at: folder)
            try await repo.nail.removeWorktree(folder)
            try await repo.nail.addWorktree(folder, branch: "T01")

            // Setelan pemilik bisa membuat git menulis path relatif.
            try await repo.git("config", "worktree.useRelativePaths", "true")
            let relative = try await repo.ticket("T02")
            #expect(try repo.read(".git", in: relative).hasPrefix("gitdir: ../"))
            try repo.write("a.txt", "ubah\n", in: relative)
            #expect(try await repo.nail.commit(relative, message: "x", excluding: []) != nil)
        }
    }

    /// Semua worktree punya repo yang sama, jadi `.git` yang diarahkan ke tetangganya harus dikenali sendiri.
    @Test func redirectedWorktreesAreRefused() async throws {
        try await withRepo { repo in
            let one = try await repo.ticket("T01"), two = try await repo.ticket("T02")
            let start = try await repo.nail.head("T01")
            try repo.write("a.txt", "maju\n")
            try repo.write("lain.txt", "lain")
            let next = try #require(try await repo.nail.commit(repo.root, message: "maju", excluding: []))
            try repo.write("a.txt", "dua\n", in: two)
            _ = try await repo.nail.commit(two, message: "dua", excluding: [])
            for folder in [repo.root, two] { try repo.write("belum.txt", "belum", in: folder) }

            let link = one.appendingPathComponent(".git"), original = try repo.read(".git", in: one)
            let common = repo.root.appendingPathComponent(".git"), aside = repo.base.appendingPathComponent("T01-asli")
            let files = FileManager.default
            let redirects: [(String, () throws -> Void)] = [
                ("folder project", { try repo.write(".git", "gitdir: \(common.path)\n", in: one) }),
                ("T02", { try repo.write(".git", "gitdir: \(common.path)/worktrees/T02\n", in: one) }),
                ("symlink ke repo", { try files.createSymbolicLink(at: link, withDestinationURL: common) }),
                ("symlink ke T02", { try files.createSymbolicLink(at: link, withDestinationURL: two.appendingPathComponent(".git")) }),
                ("hard link ke T02", { try files.linkItem(at: two.appendingPathComponent(".git"), to: link) }),
                ("folder palsu", {
                    try repo.write(".git/HEAD", "ref: refs/heads/main\n", in: one)
                    try repo.write(".git/commondir", common.path + "\n", in: one)
                    try repo.write(".git/gitdir", link.path + "\n", in: one)
                    try files.copyItem(at: common.appendingPathComponent("index"), to: link.appendingPathComponent("index"))
                }),
                ("folder menjadi symlink", {
                    try files.moveItem(at: one, to: aside)
                    try files.createSymbolicLink(at: one, withDestinationURL: two)
                }),
            ]
            let operations: [(String, () async throws -> Void)] = [
                ("commit", { _ = try await repo.nail.commit(one, message: "x", excluding: []) }),
                ("merge", { _ = try await repo.nail.merge("main", into: one, keepConflict: true) }),
                ("restore", { try await repo.nail.restore(["a.txt"], to: start, in: one) }),
                ("reset", { try await repo.nail.reset(one, to: start, keepingAs: "x") }),
                ("removeWorktree", { try await repo.nail.removeWorktree(one) }),
            ]
            func snapshot() async throws -> [String] {
                var result = [try await repo.git("for-each-ref"), try await repo.git("worktree", "list", "--porcelain")]
                for folder in [repo.root, two] {
                    result += [try await repo.git("status", "--porcelain", in: folder), try repo.read("a.txt", in: folder),
                               try repo.read("belum.txt", in: folder)]
                }
                return result
            }
            let before = try await snapshot()
            for (redirect, apply) in redirects {
                try files.removeItem(at: link)
                try apply()
                if redirect != "folder menjadi symlink" { try repo.write("a.txt", "agent\n", in: one) }
                for (operation, run) in operations {
                    await #expect(throws: GitFailure.self, "\(operation): \(redirect)") { try await run() }
                    try #require(try await snapshot() == before, "\(operation): \(redirect)")
                }
                if redirect == "folder menjadi symlink" {
                    try files.removeItem(at: one)
                    try files.moveItem(at: aside, to: one)
                    try repo.write(".git", original, in: one)
                } else {
                    #expect(try repo.read("a.txt", in: one) == "agent\n")
                }
            }
            #expect(try await repo.nail.head("main") == next)
            try await repo.nail.reset(one, to: start, keepingAs: "x")
        }
    }

    /// `.git` yang diganti setelah diperiksa. Filter dipakai di sini karena berjalan di tengah perintah.
    @Test func worktreeRedirectedMidwayStaysOnItsBranch() async throws {
        try await withRepo { repo in
            let folder = try await repo.ticket("T01")
            let start = try await repo.nail.head("main"), original = try repo.read(".git", in: folder)
            let redirect = repo.base.appendingPathComponent("alihkan")
            try Data("gitdir: \(repo.root.path)/.git\n".utf8).write(to: redirect)
            try await repo.git("config", "filter.alih.clean", "cp '\(redirect.path)' .git; cat")
            try repo.write(".git/info/attributes", "a.txt filter=alih\n")

            try repo.write("a.txt", "agent\n", in: folder)
            let commit = try #require(try await repo.nail.commit(folder, message: "x", excluding: []))
            #expect(try repo.read(".git", in: folder) != original)
            #expect(try await repo.nail.head("main") == start)
            #expect(try await repo.nail.head("T01") == commit)

            try repo.write(".git", original, in: folder)
            try repo.write("a.txt", "agent lagi\n", in: folder)
            try await repo.nail.reset(folder, to: start, keepingAs: "x")
            #expect(try repo.read(".git", in: folder) != original)
            #expect(try await repo.nail.head("main") == start)
            #expect(try await repo.nail.head("T01") == start)
            #expect(try repo.read("a.txt", in: folder) == "awal\n" && repo.read("a.txt") == "awal\n")
            #expect(try await repo.git("show", "refs/nail/cadangan/x:a.txt") == "agent lagi\n")
        }
    }

    // MARK: Menggabung

    @Test func conflictIsReportedAndCleanedUp() async throws {
        try await withRepo { repo in
            let (one, _) = try await repo.conflict()
            let head = try await repo.nail.head("T01")
            #expect(try await repo.nail.merge("T02", into: one, keepConflict: false) == .conflicted)
            #expect(try await repo.nail.uncommitted(at: one) == [])
            #expect(try await repo.nail.head("T01") == head)
            #expect(try repo.read("a.txt", in: one) == "satu\n")
        }
    }

    @Test func keptConflictLeavesMarkers() async throws {
        try await withRepo { repo in
            let (one, _) = try await repo.conflict()
            #expect(try await repo.nail.merge("T02", into: one, keepConflict: true) == .conflicted)
            #expect(try await repo.nail.conflictMarkers(in: one) == ["a.txt"])
            // Penggabungan yang belum selesai tidak ditimpa atau dibatalkan oleh yang berikutnya.
            await #expect(throws: GitFailure.self) { try await repo.nail.merge("T02", into: one, keepConflict: false) }
            #expect(try await repo.nail.conflictMarkers(in: one) == ["a.txt"])

            try repo.write("a.txt", "satu dan dua\n", in: one)
            #expect(try await repo.nail.conflictMarkers(in: one) == [])
            let commit = try #require(try await repo.nail.commit(one, message: "selesai", excluding: ["a.txt"]))
            #expect(try await repo.git("rev-list", "--parents", "-n1", commit, in: one).split(separator: " ").count == 3)
            #expect(try await repo.nail.contains("T02", in: "T01"))
            #expect(try await repo.git("show", "\(commit):a.txt", in: one) == "satu dan dua\n")
        }
    }

    /// Agent yang menjalankan `git add -A` di tengah penggabungan ikut memasukkan file yang disalin.
    @Test func stagedCopiedFilesStayOutOfMergeCommits() async throws {
        try await withRepo { repo in
            let one = try await repo.stagedMerge()
            let commit = try #require(try await repo.nail.commit(one, message: "selesai", excluding: TestRepo.copied))
            #expect(try await repo.git("rev-list", "--parents", "-n1", commit).split(separator: " ").count == 3)
            try await repo.expectMergeWithoutCopies(commit)
            #expect(try repo.read(".env", in: one) == "KUNCI" && repo.read("docs/ai/diubah.md", in: one) == "KUNCI")
            #expect(try await repo.nail.uncommitted(at: one).map(\.path) == [".env"])
        }
    }

    /// Bentrok yang diganti folder berisi file yang disalin.
    @Test(arguments: [false, true]) func copiedFilesInPlaceOfAConflictStayOut(isStaged: Bool) async throws {
        try await withRepo { repo in
            let (one, _) = try await repo.conflict()
            _ = try await repo.nail.merge("T02", into: one, keepConflict: true)
            try FileManager.default.removeItem(at: one.appendingPathComponent("a.txt"))
            try repo.write("a.txt/.env", "KUNCI", in: one)
            try repo.write("a.txt/isi.txt", "isi", in: one)
            if isStaged { try await repo.git("add", "-A", in: one) }
            let commit = try #require(try await repo.nail.commit(one, message: "x", excluding: ["a.txt/.env"]))
            #expect(try await repo.git("ls-tree", "-r", "--name-only", commit) == "a.txt/isi.txt\n")
            #expect(try repo.read("a.txt/.env", in: one) == "KUNCI")
        }
    }

    @Test func markersAreNotReadThroughLinks() async throws {
        try await withRepo { repo in
            let (one, _) = try await repo.conflict()
            _ = try await repo.nail.merge("T02", into: one, keepConflict: true)
            let outside = repo.base.appendingPathComponent("luar.txt")
            try Data("<<<<<<< x\n>>>>>>> y\n".utf8).write(to: outside)
            let file = one.appendingPathComponent("a.txt")
            try FileManager.default.removeItem(at: file)
            try FileManager.default.createSymbolicLink(at: file, withDestinationURL: outside)
            #expect(try await repo.nail.conflictMarkers(in: one) == [])
        }
    }

    @Test func cleanMergeReturnsItsCommit() async throws {
        try await withRepo { repo in
            let one = try await repo.ticket("T01"), two = try await repo.ticket("T02")
            try repo.write("satu.txt", "1", in: one)
            try repo.write("dua.txt", "2", in: two)
            _ = try await repo.nail.commit(one, message: "1", excluding: [])
            _ = try await repo.nail.commit(two, message: "2", excluding: [])
            guard case .merged(let commit) = try await repo.nail.merge("T02", into: one, keepConflict: false) else {
                Issue.record("seharusnya tergabung"); return
            }
            #expect(try await repo.nail.head("T01") == commit)
            #expect(try await repo.nail.contains("T02", in: commit))
            #expect(try await repo.nail.merge("T02", into: one, keepConflict: false) == .merged(commit))
        }
    }

    /// Penggabungan yang tidak sempat mulai bukan bentrok, dan kunci milik proses lain dibiarkan.
    @Test func mergeThatCannotStartIsAFailure() async throws {
        try await withRepo { repo in
            let (one, _) = try await repo.conflict()
            let gitDir = try await repo.git("rev-parse", "--absolute-git-dir", in: one).trimmingCharacters(in: .newlines)
            let lock = gitDir + "/index.lock"
            try Data().write(to: URL(fileURLWithPath: lock))
            for keep in [true, false] {
                await #expect(throws: GitFailure.self) { try await repo.nail.merge("T02", into: one, keepConflict: keep) }
            }
            #expect(FileManager.default.fileExists(atPath: lock))
            #expect(try repo.read("a.txt", in: one) == "satu\n")
        }
    }

    // MARK: Mengembalikan

    @Test func restoreOnlyTouchesTheGivenPaths() async throws {
        try await withRepo { repo in
            let folder = try await repo.ticket("T01")
            let start = try await repo.nail.head("T01")
            let outside = repo.base.appendingPathComponent("luar.txt")
            try Data("luar".utf8).write(to: outside)
            try repo.write("a.txt", "ubah\n", in: folder)
            try repo.write("baru.txt", "baru", in: folder)
            try repo.write("tetap.txt", "tetap", in: folder)
            try repo.write("folder/isi.txt", "isi", in: folder)
            try FileManager.default.createSymbolicLink(at: folder.appendingPathComponent("tautan"), withDestinationURL: outside)
            try FileManager.default.createSymbolicLink(at: folder.appendingPathComponent("induk"), withDestinationURL: repo.base)

            // Folder, jalan keluar, dan isi di balik symlink ditolak sebelum ada yang berubah.
            for bad in ["folder", "../luar.txt", outside.path, "induk/luar.txt", ".git", ""] {
                await #expect(throws: GitFailure.self) { try await repo.nail.restore(["a.txt", bad], to: start, in: folder) }
            }
            #expect(try repo.read("a.txt", in: folder) == "ubah\n")

            try await repo.nail.restore(["a.txt", "baru.txt", "tautan", "sudah-hilang"], to: start, in: folder)
            #expect(try repo.read("a.txt", in: folder) == "awal\n")
            #expect(!repo.exists("baru.txt", in: folder))
            #expect(try repo.read("tetap.txt", in: folder) == "tetap")
            #expect(try String(contentsOf: outside, encoding: .utf8) == "luar")
            #expect(try await repo.nail.uncommitted(at: folder).map(\.path).sorted() == ["folder/isi.txt", "induk", "tetap.txt"])
        }
    }

    @Test func resetKeepsABackup() async throws {
        try await withRepo { repo in
            let folder = try await repo.ticket("T01")
            let start = try await repo.nail.head("T01")
            try repo.write("b.txt", "commit", in: folder)
            let work = try #require(try await repo.nail.commit(folder, message: "b", excluding: []))
            try repo.write("a.txt", "belum\n", in: folder)
            try repo.write("baru é.txt", "baru", in: folder)
            let ref = "refs/nail/cadangan/T01-develop-1"
            try await repo.nail.reset(folder, to: start, keepingAs: "T01-develop-1")
            #expect(try await repo.git("show", "\(ref):a.txt") == "belum\n")
            #expect(try await repo.git("show", "\(ref):baru é.txt") == "baru")
            #expect(try await repo.nail.contains(work, in: ref))
            #expect(try await repo.nail.head("T01") == start)
            #expect(try await repo.nail.uncommitted(at: folder) == [])
            #expect(!repo.exists("baru é.txt", in: folder) && !repo.exists("b.txt", in: folder))
            #expect(try repo.read("a.txt", in: folder) == "awal\n")

            // Nama yang sama tidak membuang cadangan lama.
            let old = try await repo.nail.head(ref)
            try repo.write("a.txt", "kedua\n", in: folder)
            try await repo.nail.reset(folder, to: start, keepingAs: "T01-develop-1")
            #expect(try await repo.git("show", "\(ref):a.txt") == "kedua\n")
            #expect(try await repo.nail.contains(old, in: ref))
        }
    }

    @Test func resetDoesNothingWhenSavingFails() async throws {
        try await withRepo { repo in
            let folder = try await repo.ticket("T01")
            let start = try await repo.nail.head("T01")
            try repo.write("a.txt", "belum\n", in: folder)
            try repo.write("baru.txt", "baru", in: folder)
            await #expect(throws: GitFailure.self) { try await repo.nail.reset(folder, to: start, keepingAs: "nama buruk..") }
            // File yang tidak bisa dibaca tidak bisa disimpan.
            let file = folder.appendingPathComponent("baru.txt").path
            try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: file)
            await #expect(throws: GitFailure.self) { try await repo.nail.reset(folder, to: start, keepingAs: "x") }
            try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: file)
            #expect(try repo.read("a.txt", in: folder) == "belum\n")
            #expect(try repo.read("baru.txt", in: folder) == "baru")
            await #expect(throws: GitFailure.self) { try await repo.nail.head("refs/nail/cadangan/x") }
        }
    }

    /// File yang diabaikan tetap di tempatnya. Kalau akan ditimpa, isinya ikut disimpan.
    @Test func resetSavesIgnoredFilesItWouldOverwrite() async throws {
        try await withRepo { repo in
            let folder = try await repo.ticket("T01")
            try repo.write("setelan", "lama", in: folder)
            let start = try #require(try await repo.nail.commit(folder, message: "setelan", excluding: []))
            try FileManager.default.removeItem(at: folder.appendingPathComponent("setelan"))
            try repo.write(".gitignore", "setelan\ncache\n", in: folder)
            _ = try await repo.nail.commit(folder, message: "abaikan", excluding: [])
            try repo.write("setelan", "milik saya", in: folder)
            try repo.write("cache", "cache", in: folder)
            try await repo.nail.reset(folder, to: start, keepingAs: "x")
            #expect(try repo.read("setelan", in: folder) == "lama")
            #expect(try repo.read("cache", in: folder) == "cache")
            #expect(try await repo.git("show", "refs/nail/cadangan/x:setelan") == "milik saya")
        }
    }

    @Test func resetClearsAnUnfinishedMerge() async throws {
        try await withRepo { repo in
            let (one, _) = try await repo.conflict()
            let head = try await repo.nail.head("T01")
            _ = try await repo.nail.merge("T02", into: one, keepConflict: true)
            try await repo.nail.reset(one, to: head, keepingAs: "bentrok")
            #expect(try await repo.nail.uncommitted(at: one) == [])
            #expect(try await repo.git("show", "refs/nail/cadangan/bentrok:a.txt").contains("<<<<<<<"))
            #expect(try await repo.nail.merge("T02", into: one, keepConflict: false) == .conflicted)
        }
    }

    @Test func resetLeavesCopiedFilesAlone() async throws {
        try await withRepo { repo in
            let folder = try await repo.ticket("T01")
            let start = try await repo.nail.head("T01")
            let secret = "KUNCI=rahasia é\r\n\n"
            try repo.write(".env", secret, in: folder)
            try repo.write(".claude/lokal.json", secret, in: folder)
            try repo.write(".env.contoh", "contoh", in: folder)
            try repo.write("baru.txt", "baru", in: folder)
            try await repo.nail.reset(folder, to: start, keepingAs: "x", excluding: [".env", ".claude/", "tidak-ada", ""])

            #expect(try repo.read(".env", in: folder) == secret && repo.read(".claude/lokal.json", in: folder) == secret)
            #expect(!repo.exists("baru.txt", in: folder) && !repo.exists(".env.contoh", in: folder))
            #expect(try await repo.git("ls-tree", "-r", "--name-only", "refs/nail/cadangan/x") == ".env.contoh\na.txt\nbaru.txt\n")
            #expect(try await !repo.reachableContents().contains("KUNCI"))
            // Juga tidak tertinggal sebagai objek lepas.
            let hash = try await repo.git("hash-object", ".env", in: folder).trimmingCharacters(in: .newlines)
            #expect(try await !repo.git("cat-file", "--batch-all-objects", "--batch-check").contains(hash))

            // Sudah terlanjur di index, dan diabaikan .gitignore.
            try await repo.git("add", ".env", in: folder)
            try repo.write(".gitignore", ".claude\n", in: folder)
            try await repo.nail.reset(folder, to: start, keepingAs: "y", excluding: [".env", ".claude"])
            #expect(try repo.read(".env", in: folder) == secret && repo.read(".claude/lokal.json", in: folder) == secret)
            #expect(try await !repo.reachableContents().contains("KUNCI"))
        }
    }

    /// File yang dikecualikan tetapi dikenal git: isi buatan sendiri tetap di folder, isi yang sama dengan commit ikut kembali.
    @Test func resetKeepsLocalContentOfTrackedExcludedFiles() async throws {
        try await withRepo { repo in
            let folder = try await repo.ticket("T01")
            let excluded = [".env", "docs/ai"]
            try repo.write(".env", "contoh", in: folder)
            try repo.write("docs/ai/a.md", "lama", in: folder)
            try repo.write("docs/ai/b.md", "lama", in: folder)
            let start = try #require(try await repo.nail.commit(folder, message: "awal", excluding: []))
            try repo.write("docs/ai/a.md", "baru", in: folder)
            try repo.write("docs/ai/c.md", "baru", in: folder)
            _ = try await repo.nail.commit(folder, message: "dokumen", excluding: [])

            // Dikenal di HEAD dan di tujuan.
            try repo.write(".env", "KUNCI", in: folder)
            try repo.write("docs/ai/b.md", "KUNCI", in: folder)
            try repo.write("a.txt", "ubah\n", in: folder)
            try await repo.nail.reset(folder, to: start, keepingAs: "x", excluding: excluded)
            #expect(try repo.read(".env", in: folder) == "KUNCI" && repo.read("docs/ai/b.md", in: folder) == "KUNCI")
            #expect(try repo.read("docs/ai/a.md", in: folder) == "lama" && !repo.exists("docs/ai/c.md", in: folder))
            #expect(try repo.read("a.txt", in: folder) == "awal\n")
            #expect(try await repo.git("show", "refs/nail/cadangan/x:docs/ai/a.md") == "baru")
            #expect(try await repo.git("show", "refs/nail/cadangan/x:.env") == "contoh")
            #expect(try await repo.nail.head("T01") == start)

            // Hanya dikenal di tujuan.
            try await repo.git("rm", "-q", "--cached", ".env", in: folder)
            try await repo.git("commit", "-qm", "tanpa env", in: folder)
            try await repo.nail.reset(folder, to: start, keepingAs: "y", excluding: excluded)
            #expect(try repo.read(".env", in: folder) == "KUNCI")
            #expect(try await !repo.reachableContents().contains("KUNCI"))
        }
    }

    /// Tujuan membutuhkan file biasa di tempat folder yang berisi file yang disalin.
    @Test func resetRefusesToReplaceCopiedFiles() async throws {
        try await withRepo { repo in
            let folder = try await repo.ticket("T01")
            try repo.write("setelan", "file", in: folder)
            let start = try #require(try await repo.nail.commit(folder, message: "file", excluding: []))
            try FileManager.default.removeItem(at: folder.appendingPathComponent("setelan"))
            _ = try await repo.nail.commit(folder, message: "hapus", excluding: [])
            let head = try await repo.nail.head("T01")
            try repo.write("setelan/.env", "KUNCI", in: folder)
            try repo.write("a.txt", "ubah\n", in: folder)
            await #expect(throws: GitFailure.self) {
                try await repo.nail.reset(folder, to: start, keepingAs: "x", excluding: ["setelan/.env"])
            }
            #expect(try repo.read("setelan/.env", in: folder) == "KUNCI" && repo.read("a.txt", in: folder) == "ubah\n")
            #expect(try await repo.nail.head("T01") == head)
            // Ditolak sebelum cadangan dibuat.
            #expect(try await repo.git("for-each-ref", "refs/nail") == "")
            #expect(try await !repo.reachableContents().contains("KUNCI"))
        }
    }

    /// Yang dibawa penggabungan bukan file yang disalin. Kalau tertinggal, penggabungan berikutnya tertolak.
    @Test func resetTakesBackMergedExcludedFiles() async throws {
        try await withRepo { repo in
            let one = try await repo.ticket("T01"), two = try await repo.ticket("T02")
            for (folder, text) in [(one, "satu\n"), (two, "dua\n")] {
                try repo.write("a.txt", text, in: folder)
                try repo.write("docs/ai/bentrok.md", text, in: folder)
            }
            try repo.write("docs/ai/tambahan.md", "dua\n", in: two)
            _ = try await repo.nail.commit(one, message: "satu", excluding: [])
            _ = try await repo.nail.commit(two, message: "dua", excluding: [])
            let head = try await repo.nail.head("T01")
            for name in ["x", "y"] {
                #expect(try await repo.nail.merge("T02", into: one, keepConflict: true) == .conflicted)
                try repo.write(".env", "KUNCI", in: one)
                try await repo.nail.reset(one, to: head, keepingAs: name, excluding: ["docs/ai", ".env"])
                #expect(try repo.read("docs/ai/bentrok.md", in: one) == "satu\n" && !repo.exists("docs/ai/tambahan.md", in: one))
                #expect(try repo.read(".env", in: one) == "KUNCI")
                #expect(try await repo.nail.uncommitted(at: one).map(\.path) == [".env"])
                #expect(try await repo.git("show", "refs/nail/cadangan/\(name):docs/ai/bentrok.md").contains("<<<<<<<"))
            }
            #expect(try await !repo.reachableContents().contains("KUNCI"))
        }
    }

    @Test func resetLeavesStagedCopiedFilesDuringAMerge() async throws {
        try await withRepo { repo in
            let one = try await repo.stagedMerge()
            let head = try await repo.nail.head("T01")
            try await repo.nail.reset(one, to: head, keepingAs: "x", excluding: TestRepo.copied)
            try await repo.expectMergeWithoutCopies("refs/nail/cadangan/x")
            #expect(try repo.read(".env", in: one) == "KUNCI" && repo.read("docs/ai/diubah.md", in: one) == "KUNCI")
            #expect(try repo.read("a.txt", in: one) == "satu\n" && repo.read("docs/ai/bentrok.md", in: one) == "satu\n")
            #expect(try repo.read("docs/ai/hapus.md", in: one) == "satu\n" && !repo.exists("docs/ai/bawaan.md", in: one))
            #expect(try await repo.nail.head("T01") == head)
            #expect(try await repo.git("status", "--porcelain", "--untracked-files=all", in: one) == "?? .env\n?? docs/ai/diubah.md\n")
        }
    }

    // MARK: Memajukan branch tujuan

    @Test func forwardMovesOnlyACleanTarget() async throws {
        try await withRepo { repo in
            let folder = try await repo.ticket("T01")
            try repo.write("a.txt", "maju\n", in: folder)
            try repo.write("baru.txt", "baru", in: folder)
            _ = try await repo.nail.commit(folder, message: "maju", excluding: [])
            let start = try await repo.nail.head("main")

            func expectBlocked(_ block: ForwardBlock, head: String, _ content: String) async throws {
                await #expect(throws: block) { try await repo.nail.fastForward("main", to: "T01") }
                #expect(try await repo.nail.head("HEAD") == head)
                #expect(try repo.read("a.txt") == content)
            }
            try await repo.git("checkout", "-qb", "lain")
            try await expectBlocked(.wrongBranch("lain"), head: start, "awal\n")
            try await repo.git("checkout", "-q", "main")
            try repo.write("a.txt", "milik pemilik\n")
            try await expectBlocked(.uncommitted(["a.txt"]), head: start, "milik pemilik\n")
            try repo.write("a.txt", "awal\n")
            // File yang diabaikan pun tidak boleh tertimpa.
            try repo.write(".git/info/exclude", "baru.txt\n")
            try repo.write("baru.txt", "milik pemilik")
            try await expectBlocked(.uncommitted(["baru.txt"]), head: start, "awal\n")
            #expect(try repo.read("baru.txt") == "milik pemilik")
            try FileManager.default.removeItem(at: repo.root.appendingPathComponent("baru.txt"))
            // File yang diabaikan juga bisa berada di tempat sebuah folder.
            try repo.write("folder/isi.txt", "isi", in: folder)
            let next = try #require(try await repo.nail.commit(folder, message: "folder", excluding: []))
            try repo.write(".git/info/exclude", "folder\n")
            try repo.write("folder", "milik pemilik")
            try await expectBlocked(.uncommitted(["folder"]), head: start, "awal\n")
            #expect(try repo.read("folder") == "milik pemilik")
            try FileManager.default.removeItem(at: repo.root.appendingPathComponent("folder"))

            try await repo.nail.fastForward("main", to: "T01")
            #expect(try await repo.nail.head("main") == next)
            #expect(try repo.read("a.txt") == "maju\n")
            try await repo.nail.fastForward("main", to: start)
            #expect(try await repo.nail.head("main") == next)

            try await repo.git("checkout", "-qB", "main", start)
            try repo.write("lain.txt", "x")
            let own = try #require(try await repo.nail.commit(repo.root, message: "pemilik", excluding: []))
            try await expectBlocked(.diverged, head: own, "awal\n")
        }
    }

    @Test func dirtyDocumentsDoNotBlock() async throws {
        try await withRepo { repo in
            try repo.write("docs/ai/lama.md", "lama")
            _ = try await repo.nail.commit(repo.root, message: "dokumen", excluding: [])
            let folder = try await repo.ticket("T01")
            try repo.write("a.txt", "maju\n", in: folder)
            let next = try #require(try await repo.nail.commit(folder, message: "maju", excluding: []))
            try repo.write("docs/ai/lama.md", "diubah")
            try repo.write("docs/ai/rencana.md", "baru")
            try await repo.git("add", "docs/ai/rencana.md")
            #expect(try await repo.nail.uncommitted(at: repo.root) == [])
            try await repo.nail.fastForward("main", to: "T01")
            #expect(try await repo.nail.head("main") == next)
            #expect(try repo.read("docs/ai/lama.md") == "diubah")
            #expect(try repo.read("docs/ai/rencana.md") == "baru")

            // Kecuali dokumen yang sama juga berubah di tujuan.
            try repo.write("docs/ai/lama.md", "dari ticket", in: folder)
            _ = try await repo.nail.commit(folder, message: "dokumen", excluding: [])
            await #expect(throws: ForwardBlock.uncommitted(["docs/ai/lama.md"])) { try await repo.nail.fastForward("main", to: "T01") }
            #expect(try repo.read("docs/ai/lama.md") == "diubah")
        }
    }

    /// Claude Code membuat `.claude` di folder project.
    @Test func onlyUntrackedClaudeFilesAreIgnored() async throws {
        try await withRepo { repo in
            let folder = try await repo.ticket("T01")
            try repo.write(".claude/settings.json", "{}", in: folder)
            let next = try #require(try await repo.nail.commit(folder, message: "setelan", excluding: []))
            let start = try await repo.nail.head("main")

            // Akan ditimpa.
            try repo.write(".claude/settings.json", "milik pemilik")
            await #expect(throws: ForwardBlock.uncommitted([".claude/settings.json"])) { try await repo.nail.fastForward("main", to: "T01") }
            #expect(try repo.read(".claude/settings.json") == "milik pemilik")
            #expect(try await repo.nail.head("main") == start)

            // Baru, tetapi sudah masuk index.
            try FileManager.default.removeItem(at: repo.root.appendingPathComponent(".claude"))
            try repo.write(".claude/lokal.json", "lokal")
            try await repo.git("add", ".claude")
            await #expect(throws: ForwardBlock.uncommitted([".claude/lokal.json"])) { try await repo.nail.fastForward("main", to: "T01") }
            try await repo.git("rm", "-q", "--cached", ".claude/lokal.json")

            // Repo lain di dalamnya, seperti worktree milik Claude Code, juga tidak menghalangi.
            try repo.write(".claude/worktrees/x/a.txt", "x")
            try await repo.git("init", "-q", in: repo.root.appendingPathComponent(".claude/worktrees/x"))
            try await repo.nail.fastForward("main", to: "T01")
            #expect(try await repo.nail.head("main") == next)
            #expect(try repo.read(".claude/lokal.json") == "lokal")

            try repo.write("a.txt", "maju\n", in: folder)
            _ = try await repo.nail.commit(folder, message: "maju", excluding: [])
            try repo.write(".claude/settings.json", "diubah")
            await #expect(throws: ForwardBlock.uncommitted([".claude/settings.json"])) { try await repo.nail.fastForward("main", to: "T01") }
            #expect(try repo.read(".claude/settings.json") == "diubah" && repo.read("a.txt") == "awal\n")
        }
    }

    /// Git mengganti isi file lebih dulu, baru memindahkan branch. Kalau berhenti di antaranya, isinya dikembalikan.
    @Test func halfFinishedForwardIsUndone() async throws {
        try await withRepo { repo in
            try repo.write("hapus.txt", "hapus")
            _ = try await repo.nail.commit(repo.root, message: "hapus", excluding: [])
            let folder = try await repo.ticket("T01")
            try repo.write("a.txt", "maju\n", in: folder)
            try repo.write("baru.txt", "baru", in: folder)
            try FileManager.default.removeItem(at: folder.appendingPathComponent("hapus.txt"))
            _ = try await repo.nail.commit(folder, message: "maju", excluding: [])
            let start = try await repo.nail.head("main")
            try repo.write("docs/ai/x.md", "dokumen")

            func expectUntouched() async throws {
                #expect(try await repo.nail.head("main") == start)
                #expect(try await repo.nail.uncommitted(at: repo.root) == [])
                #expect(try repo.read("a.txt") == "awal\n" && repo.exists("hapus.txt") && !repo.exists("baru.txt"))
                #expect(try repo.read("docs/ai/x.md") == "dokumen")
            }
            let lock = repo.root.appendingPathComponent(".git/refs/heads/main.lock")
            try Data().write(to: lock)
            await #expect(throws: ForwardBlock.failed) { try await repo.nail.fastForward("main", to: "T01") }
            try await expectUntouched()
            try FileManager.default.removeItem(at: lock)

            // Filter wajib yang gagal di tengah penulisan file.
            try await repo.git("config", "filter.rusak.smudge", "false")
            try await repo.git("config", "filter.rusak.required", "true")
            try repo.write(".git/info/attributes", "baru.txt filter=rusak\n")
            await #expect(throws: ForwardBlock.failed) { try await repo.nail.fastForward("main", to: "T01") }
            try FileManager.default.removeItem(at: repo.root.appendingPathComponent(".git/info/attributes"))
            try await expectUntouched()

            try await repo.nail.fastForward("main", to: "T01")
            #expect(!repo.exists("hapus.txt"))
        }
    }
}

// MARK: - Repo sementara

/// Repo di folder sementara dengan satu commit berisi `a.txt`. Git di sini tidak membaca config komputer ini.
private struct TestRepo: Sendable {
    let base: URL
    var root: URL { base.appendingPathComponent("repo uji é") }
    var nail: GitRepository { GitRepository(root: root) }
    let environment: [String: String]

    @discardableResult
    func git(_ arguments: String..., in folder: URL? = nil) async throws -> String {
        let clean = ProcessInfo.processInfo.environment.filter { !$0.key.hasPrefix("GIT_") }
        let result = await ManagedProcess.run(URL(fileURLWithPath: "/usr/bin/git"), arguments, in: folder ?? root,
                                              environment: clean.merging(environment) { $1 }, timeout: .seconds(30))
        try #require(result.succeeded, "git \(arguments): \(result.output)")
        return result.output
    }

    /// Branch dan worktree baru dari `main`.
    func ticket(_ name: String) async throws -> URL {
        let folder = base.appendingPathComponent("Application Support/\(name)")
        try await nail.createBranch(name, at: "main")
        try await nail.addWorktree(folder, branch: name)
        return folder
    }

    /// Dua ticket yang mengubah baris yang sama.
    func conflict() async throws -> (URL, URL) {
        let one = try await ticket("T01"), two = try await ticket("T02")
        try write("a.txt", "satu\n", in: one)
        try write("a.txt", "dua\n", in: two)
        _ = try await nail.commit(one, message: "satu", excluding: [])
        _ = try await nail.commit(two, message: "dua", excluding: [])
        return (one, two)
    }

    static let copied = [".env", "docs/ai"]

    /// Penggabungan T02 ke T01 yang bentroknya sudah diselesaikan lalu dimasukkan semuanya ke index, beserta file yang disalin.
    func stagedMerge() async throws -> URL {
        let one = try await ticket("T01"), two = try await ticket("T02")
        for (folder, text) in [(one, "satu\n"), (two, "dua\n")] {
            for name in ["a.txt", "docs/ai/bentrok.md", "docs/ai/hapus.md"] { try write(name, text, in: folder) }
        }
        for name in ["docs/ai/bawaan.md", "docs/ai/diubah.md"] { try write(name, "dua\n", in: two) }
        _ = try await nail.commit(one, message: "satu", excluding: [])
        _ = try await nail.commit(two, message: "dua", excluding: [])
        #expect(try await nail.merge("T02", into: one, keepConflict: true) == .conflicted)
        for name in ["a.txt", "docs/ai/bentrok.md"] { try write(name, "selesai\n", in: one) }
        try FileManager.default.removeItem(at: one.appendingPathComponent("docs/ai/hapus.md"))
        for name in [".env", "docs/ai/diubah.md"] { try write(name, "KUNCI", in: one) }
        try await git("add", "-A", in: one)
        return one
    }

    /// Penyelesaian bentrok dan yang dibawa penggabungan ada di `commit`; isi buatan sendiri tidak.
    func expectMergeWithoutCopies(_ commit: String) async throws {
        #expect(try await git("ls-tree", "-r", "--name-only", commit)
                == "a.txt\ndocs/ai/bawaan.md\ndocs/ai/bentrok.md\ndocs/ai/diubah.md\n")
        #expect(try await git("show", "\(commit):a.txt") == "selesai\n")
        #expect(try await git("show", "\(commit):docs/ai/bentrok.md") == "selesai\n")
        #expect(try await git("show", "\(commit):docs/ai/diubah.md") == "dua\n")
        #expect(try await !reachableContents().contains("KUNCI"))
    }

    /// Isi semua objek yang bisa dicapai dari ref mana pun.
    func reachableContents() async throws -> String {
        let objects = try await git("rev-list", "--objects", "--no-object-names", "--all").split(separator: "\n").map(String.init)
        var contents = ""
        for object in objects where try await git("cat-file", "-t", object) == "blob\n" { contents += try await git("cat-file", "-p", object) }
        return contents
    }

    func write(_ path: String, _ text: String, in folder: URL? = nil) throws {
        let file = (folder ?? root).appendingPathComponent(path)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: file)
    }

    func read(_ path: String, in folder: URL? = nil) throws -> String {
        try String(contentsOf: (folder ?? root).appendingPathComponent(path), encoding: .utf8)
    }

    func exists(_ path: String, in folder: URL? = nil) -> Bool {
        FileManager.default.fileExists(atPath: (folder ?? root).appendingPathComponent(path).path)
    }

    func listing(_ folder: URL) throws -> [String] { try FileManager.default.subpathsOfDirectory(atPath: folder.path).sorted() }
}

private func withRepo(identity: String = "[user]\nname = Uji\nemail = uji@contoh.id\n",
                      _ body: (TestRepo) async throws -> Void) async throws {
    // Path aslinya, karena folder sementara di macOS adalah symlink.
    let base = FileManager.default.temporaryDirectory.resolvingSymlinksInPath().appendingPathComponent("nail-tes-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: base) }
    let config = base.appendingPathComponent("gitconfig")
    let environment = ["GIT_CONFIG_GLOBAL": config.path, "GIT_CONFIG_SYSTEM": "/dev/null", "XDG_CONFIG_HOME": base.path]
    let repo = TestRepo(base: base, environment: environment)
    try repo.write("a.txt", "awal\n")
    try Data(identity.utf8).write(to: config)
    try await GitRepository.$extraEnvironment.withValue(environment) {
        try await repo.git("init", "-q", "-b", "main")
        try await repo.git("add", ".")
        try await repo.git("-c", "user.name=Uji", "-c", "user.email=uji@contoh.id", "commit", "-qm", "awal")
        try await body(repo)
    }
}
