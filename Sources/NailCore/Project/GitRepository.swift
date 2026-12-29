import Foundation

/// Alasan sebuah folder belum bisa dipakai untuk mengerjakan ticket.
public enum GitIssue: Error, Equatable, Sendable {
    case notARepository, notTheRoot, noCommit, detached, hasSubmodules

    public var message: String {
        switch self {
        case .notARepository: "Folder project ini belum memakai git."
        case .notTheRoot: "Folder ini hanya bagian dari project git yang lebih besar. Pilih folder utamanya."
        case .noCommit: "Project ini belum punya commit pertama."
        case .detached: "Project ini sedang tidak berada di sebuah branch. Pindah ke branch dulu."
        case .hasSubmodules: "Project ini berisi repo git lain di dalamnya. Nail belum mendukungnya."
        }
    }
}

/// Hanya untuk log lokal: isinya bisa memuat path dan keluaran perintah.
public struct GitFailure: Error, Sendable { public let command: String, output: String }

public struct FileChange: Codable, Hashable, Sendable {
    public enum Kind: String, Codable, Sendable { case added, modified, deleted, renamed }
    /// Untuk `renamed`, ini nama barunya.
    public let path: String, kind: Kind, isSymlink: Bool

    public init(path: String, kind: Kind, isSymlink: Bool = false) {
        (self.path, self.kind, self.isSymlink) = (path, kind, isSymlink)
    }
}

public enum MergeOutcome: Equatable, Sendable { case merged(String), conflicted }

public enum ForwardBlock: Error, Equatable, Sendable {
    /// Branch yang sedang terbuka; kosong kalau tidak berada di branch mana pun.
    case wrongBranch(String)
    case uncommitted([String]), diverged
    /// Git gagal karena hal lain, misalnya disk penuh atau repo sedang dikunci.
    case failed
}

/// Semua perintah git milik Nail. Hook dan program lain dari setelan pemilik dimatikan per perintah; setelannya sendiri tidak diubah.
///
/// Filter isi file seperti LFS dan git-crypt tetap berjalan. Tanpanya, yang masuk commit adalah isi mentahnya.
///
/// Membatalkan Task tidak memotong git di tengah jalan, supaya folder tidak tertinggal setengah jadi.
/// Operasi yang mengubah repo harus diantrekan pemanggilnya.
public struct GitRepository: Sendable {
    /// Folder yang sudah diperiksa. Selain folder project, hanya `verify` yang membuatnya, dan lokasi repo-nya diberikan ke
    /// setiap perintah: `.git` di folder itu bisa diganti agent kapan saja, jadi git tidak boleh mencarinya lagi.
    private struct Place {
        let url: URL
        var environment: [String: String] = [:]
    }

    private let root: Place

    public init(root: URL) { self.root = Place(url: root) }

    // MARK: Menyiapkan folder

    public static func issue(at root: URL) async -> GitIssue? {
        let repo = GitRepository(root: root)
        guard let place = try? await repo.lines(["rev-parse", "--is-inside-work-tree", "--show-prefix"], in: repo.root),
              place.first == "true" else { return .notARepository }
        guard place.dropFirst().allSatisfy(\.isEmpty) else { return .notTheRoot }
        guard let head = try? await repo.head("HEAD") else {
            // HEAD yang rusak bukan berarti belum ada commit.
            return (try? await repo.isUnborn()) == true ? .noCommit : .notARepository
        }
        guard (try? await repo.currentBranch()) != nil else { return .detached }
        guard let tree = try? await repo.names(["ls-tree", "-r", "-z", head], in: repo.root) else { return .notARepository }
        return tree.contains { $0.hasPrefix("160000 ") } ? .hasSubmodules : nil
    }

    /// Isi commit pertama kalau folder ini disiapkan sekarang. Folder itu sendiri tidak diubah.
    /// Repo lain di dalamnya muncul sebagai nama yang diakhiri garis miring.
    public static func filesForFirstCommit(at root: URL) async throws -> [String] {
        let repo = GitRepository(root: root)
        let list = ["ls-files", "-z", "--others", "--exclude-standard"]
        if try await repo.needsInit() {
            // Repo sementara di luar folder, supaya aturan .gitignore dibaca git sendiri.
            return try await withTemporaryFolder { temporary in
                let place = ["GIT_DIR": temporary.appendingPathComponent("repo").path, "GIT_WORK_TREE": root.path]
                try await repo.change(["init", "-q"], in: repo.root, environment: place)
                return try await repo.names(list, in: repo.root, environment: place).sorted()
            }
        }
        let gone = Set(try await repo.names(["ls-files", "-z", "--deleted"], in: repo.root))
        return Set(try await repo.names(list + ["--cached"], in: repo.root)).subtracting(gone).sorted()
    }

    /// Membuat repo dan commit pertamanya. Aman diulang; project yang sudah punya commit tidak disentuh.
    public static func prepare(at root: URL) async throws {
        let repo = GitRepository(root: root)
        let isNew = try await repo.needsInit()
        if !isNew, try await !repo.isUnborn() { return }
        guard try await !filesForFirstCommit(at: root).contains(where: { $0.hasSuffix("/") }) else { throw GitIssue.hasSubmodules }
        if isNew { try await repo.change(["init", "-q", "-b", "main"], in: repo.root) }
        try await repo.change(["add", "-A", "--", "."], in: repo.root)
        try await repo.change(commitArguments("Mulai memakai git") + ["--allow-empty"], in: repo.root,
                              environment: repo.identity(in: repo.root))
    }

    /// Salah kalau repo-nya sudah ada tetapi belum punya commit.
    private func needsInit() async throws -> Bool {
        switch await Self.issue(at: root.url) {
        case .notARepository:
            // Repo yang rusak tidak dibuat ulang.
            guard fileType(at: root.url.appendingPathComponent(".git")) == nil else {
                throw GitFailure(command: "init", output: ".git sudah ada, tetapi tidak bisa dibaca")
            }
            return true
        case .notTheRoot: throw GitIssue.notTheRoot
        default: return false
        }
    }

    /// Benar hanya kalau branch yang terbuka pasti belum ada. Ref yang rusak atau tidak bisa dibaca melempar.
    private func isUnborn() async throws -> Bool {
        let branch = try await git(["symbolic-ref", "-q", "HEAD"], in: root, accepting: [0, 1])
        guard branch.status == 0 else { return false }
        return try await git(["show-ref", "--exists", branch.text], in: root, accepting: [0, 2]).status == 2
    }

    // MARK: Membaca

    public func currentBranch() async throws -> String {
        let result = try await git(["symbolic-ref", "-q", "HEAD"], in: root, accepting: [0, 1])
        guard result.status == 0 else { throw GitIssue.detached }
        return String(result.text.trimmingPrefix("refs/heads/"))
    }

    /// Commit yang ditunjuk `ref`. Branch didahulukan dari tag yang bernama sama, dan "HEAD" selalu milik folder project.
    public func head(_ ref: String) async throws -> String {
        var last = Output(status: 1, text: "", log: "")
        for name in ["refs/heads/\(ref)", ref] {
            last = try await git(["rev-parse", "--verify", "-q", "--end-of-options", "\(name)^{commit}"], in: root, accepting: [0, 1, 128])
            if last.status == 0 { return last.text }
        }
        throw GitFailure(command: "rev-parse \(ref)", output: last.log)
    }

    public func contains(_ commit: String, in ref: String) async throws -> Bool {
        let commit = try await head(commit), ref = try await head(ref)
        return try await git(["merge-base", "--is-ancestor", commit, ref], in: root, accepting: [0, 1]).status == 0
    }

    /// Commit terakhir yang dimiliki keduanya.
    func mergeBase(_ first: String, _ second: String) async throws -> String {
        try await git(["merge-base", head(first), head(second)], in: root).text
    }

    /// Commit yang terbuka di worktree, bukan di folder project.
    func head(of folder: URL) async throws -> String { try await tip(of: verify(folder)) }

    /// Benar kalau ada penggabungan yang belum di-commit di worktree itu.
    func isMerging(_ folder: URL) async throws -> Bool { try await isMerging(verify(folder)) }

    /// Perubahan yang belum di-commit, termasuk file baru. `docs/ai/` tidak dihitung.
    public func uncommitted(at folder: URL) async throws -> [FileChange] {
        let folder = try await verify(folder)
        return try await status(["."] + Self.leavingOut([Self.documents]), in: folder)
    }

    public func changes(from: String, to: String) async throws -> [FileChange] {
        try await comparison(from: from, to: to, renames: true).map(\.change)
    }

    /// `path` kosong berarti semua file.
    public func diff(from: String, to: String, path: String?) async throws -> String {
        let from = try await head(from), to = try await head(to)
        var arguments = ["diff-tree", "-r", "-p", "-M", "--no-ext-diff", "--no-textconv", "--no-color", from, to]
        if let path {
            // Tanpa nama lamanya, file yang berganti nama terlihat seperti file baru.
            let old = try await comparison(from: from, to: to, renames: true).first { $0.change.path == path }?.oldPath
            arguments += ["--"] + [path, old].compactMap(\.self).map(Self.literal)
        }
        return try await git(arguments, in: root).text
    }

    /// File bentrok yang masih berisi tanda bentrok. Symlink tidak diikuti.
    public func conflictMarkers(in folder: URL) async throws -> [String] {
        let folder = try await verify(folder)
        return try await unmerged(in: folder).filter { path in
            let file = folder.url.appendingPathComponent(path)
            guard fileType(at: file) == .typeRegular else { return false }
            return try Data(contentsOf: file, options: .mappedIfSafe).split(separator: UInt8(ascii: "\n")).contains { line in
                [UInt8(ascii: "<"), UInt8(ascii: ">")].contains { mark in
                    let rest = line.drop { $0 == mark }
                    return line.count - rest.count >= 7 && (rest.isEmpty || rest.first == UInt8(ascii: " "))
                }
            }
        }
    }

    // MARK: Branch dan worktree

    public func createBranch(_ name: String, at commit: String) async throws {
        let ref = try await branchRef(name), commit = try await head(commit)
        // Nilai lama yang kosong berarti branch-nya belum boleh ada.
        try await change(["update-ref", ref, commit, ""], in: root)
    }

    /// Ditolak kalau isinya belum tergabung ke branch yang sedang terbuka di folder project.
    public func deleteBranch(_ name: String) async throws {
        _ = try await branchRef(name)
        try await change(["branch", "-q", "-d", "--", name], in: root)
    }

    public func addWorktree(_ folder: URL, branch: String) async throws {
        // Diperiksa dulu, karena git bisa membuat branch baru dari remote yang namanya sama.
        try await git(["show-ref", "--verify", "-q", branchRef(branch)], in: root)
        try await change(["worktree", "add", "-q", "--", folder.path, branch], in: root)
    }

    /// Menghapus folder beserta isinya yang belum di-commit, seperti `.env` yang disalin. Folder project sendiri ditolak git.
    /// Folder yang sudah hilang tetap dicabut dari catatan git.
    public func removeWorktree(_ folder: URL) async throws {
        // Folder yang diganti symlink membuat git menghapus worktree yang ditunjuknya.
        if fileType(at: folder) != nil { _ = try await verify(folder) }
        try await change(["worktree", "remove", "--force", "--", folder.path], in: root)
    }

    // MARK: Commit

    /// Nil kalau tidak ada yang berubah.
    public func commit(_ folder: URL, message: String, excluding: [String]) async throws -> String? {
        let folder = try await verify(folder)
        let merging = try await isMerging(folder)
        try await stage(folder, merging: merging, excluding: Self.cleaned(excluding))

        let same = try await git(["diff-index", "--cached", "--quiet", "--no-ext-diff", "HEAD", "--"], in: folder, accepting: [0, 1])
        if same.status == 0, !merging { return nil }
        try await change(Self.commitArguments(message), in: folder, environment: identity(in: folder))
        return try await tip(of: folder)
    }

    /// Memasukkan semua perubahan ke index, kecuali `excluding`, juga kalau sudah terlanjur di index.
    ///
    /// Selama penggabungan, `excluding` di index mengikuti hasil penggabungan git sendiri. Isi lain, termasuk ubahan pada file
    /// yang dibawa penggabungan, tetap di folder saja. File bentrok berasal dari kedua branch, jadi penyelesaiannya
    /// selalu ikut, baik sudah dimasukkan ke index maupun belum.
    private func stage(_ folder: Place, merging: Bool, excluding: [String], environment: [String: String] = [:]) async throws {
        var base = "HEAD", conflicts: Set<String> = []
        if merging {
            conflicts = Set(try await unmerged(in: folder, environment: environment))
            if !excluding.isEmpty {
                let result = try await mergeResult(in: folder)
                base = result.tree
                conflicts.formUnion(result.conflicts.filter { Self.isUnder(excluding, $0) })
            }
        }
        if !excluding.isEmpty {
            try await change(["reset", "-q", base, "--"] + excluding.map(Self.literal), in: folder, environment: environment)
        }
        // Bentrok yang dihapus atau diganti folder. Isi foldernya diperiksa di bawah seperti file baru lainnya.
        let solved = conflicts.sorted().filter { Self.isPlain($0, in: folder.url) && fileType(at: folder.url.appendingPathComponent($0)) != nil }
        for batch in Self.batches(conflicts.subtracting(solved).sorted()) {
            try await change(["rm", "-q", "-r", "--cached", "--force", "--ignore-unmatch", "--"] + batch, in: folder, environment: environment)
        }
        for batch in Self.batches(solved) { try await change(["add", "--force", "--"] + batch, in: folder, environment: environment) }

        // Tidak memakai satu `add -A`: git menolak pengecualian yang juga diabaikan .gitignore.
        let scope = ["."] + Self.leavingOut(excluding)
        let new = try await untracked(scope, in: folder, environment: environment)
        // Git menganggapnya kesalahan kalau tidak ada file yang dikenal di sana.
        if try await !names(["ls-files", "-z", "--"] + scope, in: folder, environment: environment).isEmpty {
            try await change(["add", "-u", "--"] + scope, in: folder, environment: environment)
        }
        for batch in Self.batches(new) { try await change(["add", "--"] + batch, in: folder, environment: environment) }
    }

    /// Hasil penggabungan yang sedang berjalan menurut git, dihitung ulang karena index mungkin sudah diubah agent.
    private func mergeResult(in folder: Place) async throws -> (tree: String, conflicts: [String]) {
        let other = try await git(["rev-parse", "--verify", "-q", "MERGE_HEAD"], in: folder).text
        let output = try await change(["merge-tree", "--write-tree", "-z", "--name-only", "--no-messages", "--allow-unrelated-histories",
                                       "HEAD", other], in: folder, accepting: [0, 1])
        let fields = output.text.split(separator: "\0").map(String.init)
        guard let tree = fields.first else { throw GitFailure(command: "merge-tree", output: output.log) }
        return (tree, Array(fields.dropFirst()))
    }

    private static func isUnder(_ folders: [String], _ path: String) -> Bool {
        folders.contains { path == $0 || path.hasPrefix($0 + "/") }
    }

    /// Tanpa garis miring di akhir dan tanpa yang kosong, yang bagi git berarti seluruh folder.
    private static func cleaned(_ excluding: [String]) -> [String] {
        excluding.map { $0.hasSuffix("/") ? String($0.dropLast()) : $0 }.filter { !$0.isEmpty }
    }

    private static func commitArguments(_ message: String) -> [String] {
        ["commit", "-q", "--no-verify", "--no-gpg-sign", "--cleanup=whitespace", "--message=\(message)"]
    }

    // MARK: Menggabung

    /// Dengan `keepConflict`, tanda bentrok dibiarkan di folder dan `commit` menyelesaikannya.
    /// Penggabungan lain yang belum selesai di folder itu tidak disentuh dan dianggap gagal.
    public func merge(_ ref: String, into folder: URL, keepConflict: Bool) async throws -> MergeOutcome {
        let folder = try await verify(folder)
        guard try await !isMerging(folder) else {
            throw GitFailure(command: "merge \(ref)", output: "penggabungan sebelumnya belum selesai")
        }
        let commit = try await head(ref)
        do {
            try await change(["merge", "-q", "--ff", "--commit", "--no-squash", "--no-edit", "--no-verify", "--no-gpg-sign",
                              "--no-verify-signatures", "--no-autostash", "--no-log", "--cleanup=whitespace",
                              "-m", "Gabungkan \(ref)", commit], in: folder, environment: identity(in: folder))
        } catch {
            // Tanpa MERGE_HEAD, penggabungannya tidak sempat mulai.
            guard try await isMerging(folder) else { throw error }
            let conflicted = try await !unmerged(in: folder).isEmpty
            if conflicted, keepConflict { return .conflicted }
            try await change(["merge", "--abort"], in: folder)
            guard conflicted else { throw error }
            return .conflicted
        }
        return .merged(try await tip(of: folder))
    }

    // MARK: Mengembalikan

    /// Mengembalikan `paths` ke isinya di `commit`. Yang tidak ada di sana dihapus. Folder ditolak.
    public func restore(_ paths: [String], to commit: String, in folder: URL) async throws {
        let folder = try await verify(folder)
        let commit = try await head(commit)
        for path in paths where !Self.isPlain(path, in: folder.url) {
            throw GitFailure(command: "restore", output: "bukan file di folder ini: \(path)")
        }
        var known: Set<String> = []
        for batch in Self.batches(paths) {
            known.formUnion(try await names(["ls-tree", "-z", "--name-only", commit, "--"] + batch, in: folder))
        }
        let new = paths.filter { !known.contains($0) }
        for batch in Self.batches(new) {
            try await change(["rm", "-q", "--cached", "--force", "--ignore-unmatch", "--"] + batch, in: folder)
        }
        for path in new {
            // Menghapus symlink-nya sendiri, bukan tujuannya.
            let file = folder.url.appendingPathComponent(path).path
            guard unlink(file) == 0 || errno == ENOENT || errno == ENOTDIR else {
                throw GitFailure(command: "unlink \(path)", output: String(cString: strerror(errno)))
            }
        }
        for batch in Self.batches(paths.filter(known.contains)) {
            try await change(["restore", "-q", "--source=\(commit)", "--staged", "--worktree", "--"] + batch, in: folder)
        }
    }

    /// Menyimpan isi sekarang di `refs/nail/cadangan/<nama>`, lalu mengembalikan folder ke `commit`.
    ///
    /// File yang diabaikan .gitignore dibiarkan, kecuali akan tertimpa: isinya ikut disimpan. Cadangan lama dengan nama
    /// yang sama tetap tersimpan sebagai induk cadangan baru.
    ///
    /// File di `excluding`, seperti `.env` yang disalin, tidak disimpan dan tidak diubah. Itu juga berlaku kalau git
    /// mengenalnya di HEAD atau `commit`: isi buatan sendiri tetap di folder dan terlihat sebagai perubahan, dan cadangan
    /// memuat versi HEAD. Yang isinya masih sama dengan HEAD, atau dibawa penggabungan yang belum selesai, bukan file yang
    /// disalin, jadi ikut disimpan dan dikembalikan. Kalau `commit` butuh tempat yang dipakai file yang dikecualikan,
    /// misalnya file bernama sama dengan foldernya, semuanya ditolak sebelum ada yang berubah.
    public func reset(_ folder: URL, to commit: String, keepingAs name: String, excluding: [String] = []) async throws {
        let folder = try await verify(folder)
        let target = try await head(commit), current = try await tip(of: folder)
        let ref = "refs/nail/cadangan/\(name)"
        try await git(["check-ref-format", ref], in: root)
        let previous = try? await head(ref)
        let excluding = Self.cleaned(excluding)

        // Memakai index sementara, supaya index aslinya utuh sampai semuanya tersimpan.
        let (saved, goal) = try await Self.withTemporaryFolder { temporary in
            let index = ["GIT_INDEX_FILE": temporary.appendingPathComponent("index").path]
            let merging = try await isMerging(folder)
            if merging {
                let own = try await git(["rev-parse", "--path-format=absolute", "--git-path", "index"], in: folder).text
                try FileManager.default.copyItem(atPath: own, toPath: temporary.appendingPathComponent("index").path)
            } else {
                try await change(["read-tree", current], in: folder, environment: index)
            }
            try await stage(folder, merging: merging, excluding: excluding, environment: index)
            var saved = try await git(["write-tree"], in: folder, environment: index).text

            var kept: [String] = []
            if !excluding.isEmpty {
                try await change(["update-index", "-q", "--refresh"], in: folder, environment: index, accepting: [0, 1])
                kept = try await names(["diff-files", "-z", "--name-only", "--no-ext-diff", "--"] + excluding.map(Self.literal),
                                       in: folder, environment: index)
            }
            let added = Set(try await comparison(tree: saved, target).filter { $0.change.kind == .added }.map(\.change.path))
            var hidden: [String] = []
            for path in try await occupied(added.sorted(), in: folder, environment: index) {
                guard Self.isUnder(excluding, path) else { hidden.append(path); continue }
                guard added.contains(path) else { throw GitFailure(command: "reset", output: "terhalang file yang dikecualikan: \(path)") }
                kept.append(path)
            }
            if !hidden.isEmpty {
                for batch in Self.batches(hidden) { try await change(["add", "--force", "--"] + batch, in: folder, environment: index) }
                saved = try await git(["write-tree"], in: folder, environment: index).text
            }
            guard !kept.isEmpty else { return (saved, target) }
            // Tujuan yang di file tersebut sama dengan cadangan, sehingga git tidak menyentuhnya.
            try await change(["read-tree", target], in: folder, environment: index)
            for batch in Self.batches(kept) { try await change(["reset", "-q", saved, "--"] + batch, in: folder, environment: index) }
            return (saved, try await git(["write-tree"], in: folder, environment: index).text)
        }
        let parents = [current, previous].compactMap(\.self).flatMap { ["-p", $0] }
        let backup = try await git(["commit-tree", saved] + parents + ["-m", "Cadangan sebelum diulang"], in: folder,
                                   environment: identity(in: folder)).text
        try await change(["update-ref", ref, backup, previous ?? ""], in: root)

        // Setelah index berisi yang tersimpan, git hanya mengganti dan menghapus file yang ada di cadangan, dan menolak
        // kalau ada yang berubah sesudahnya. Berbeda dengan `git clean`, file yang baru muncul tidak ikut hilang.
        try await change(["read-tree", saved], in: folder)
        try await change(["update-index", "-q", "--refresh"], in: folder, accepting: [0, 1])
        try await change(["read-tree", "-m", "-u", saved, goal], in: folder)
        try await change(["reset", "-q", "--mixed", target], in: folder)
    }

    // MARK: Memajukan branch tujuan

    /// Memajukan branch yang sedang terbuka di folder project. Kalau terhalang, HEAD dan isi file tidak berubah.
    /// Perubahan di `docs/ai/` dan file baru di `.claude` hanya menghalangi kalau akan tertimpa.
    public func fastForward(_ branch: String, to ref: String) async throws(ForwardBlock) {
        do {
            try await forward(branch, to: ref)
        } catch let block as ForwardBlock {
            throw block
        } catch {
            throw .failed
        }
    }

    private func forward(_ branch: String, to ref: String) async throws {
        let current: String
        do { current = try await currentBranch() } catch GitIssue.detached { throw ForwardBlock.wrongBranch("") }
        guard current == branch else { throw ForwardBlock.wrongBranch(current) }
        // Claude Code membuat `.claude` sendiri di folder project. Yang akan tertimpa tetap diperiksa di bawah.
        let claude = Set(try await names(["ls-files", "-z", "--others", "--exclude-standard", "--", Self.literal(".claude")], in: root))
        let dirty = try await uncommitted(at: root.url).filter { $0.kind != .added || !claude.contains($0.path) }.map(\.path)
        guard dirty.isEmpty else { throw ForwardBlock.uncommitted(dirty) }
        let start = try await head(branch), target = try await head(ref)
        if try await contains(target, in: start) { return }
        guard try await contains(start, in: target) else { throw ForwardBlock.diverged }

        let steps = try await comparison(from: start, to: target, renames: false).map(\.change)
        // Dokumen yang berubah di dua tempat, dan file yang diabaikan .gitignore tetapi akan tertimpa.
        let documents = Set(try await status([Self.literal(Self.documents)], in: root).map(\.path))
        let hidden = Set(try await occupied(steps.filter { $0.kind == .added }.map(\.path), in: root))
        let blocking = documents.intersection(steps.map(\.path)).union(hidden)
        guard blocking.isEmpty else { throw ForwardBlock.uncommitted(blocking.sorted()) }

        do {
            try await change(["merge", "-q", "--ff-only", "--commit", "--no-squash", "--no-autostash", "--no-verify-signatures",
                              "--no-overwrite-ignore", target], in: root)
        } catch {
            // Git mengganti isi file sebelum memindahkan branch, jadi bisa berhenti di antaranya.
            let now = try await head(branch)
            if now == target { return }
            if now == start { try await undo(steps, from: start, to: target) }
            throw error
        }
    }

    /// Mengembalikan file yang sudah diganti git. File dengan isi lain dibiarkan, karena bisa jadi baru diubah pemilik.
    private func undo(_ steps: [FileChange], from start: String, to target: String) async throws {
        let unlike = try await Self.withTemporaryFolder { temporary in
            let index = ["GIT_INDEX_FILE": temporary.appendingPathComponent("index").path]
            try await change(["read-tree", target], in: root, environment: index)
            // Status 1 hanya berarti ada file yang berbeda.
            try await change(["update-index", "-q", "--refresh"], in: root, environment: index, accepting: [0, 1])
            return Set(try await names(["diff-files", "-z", "--name-only", "--no-ext-diff"], in: root, environment: index))
        }
        let written = steps.filter { step in
            let isMissing = fileType(at: root.url.appendingPathComponent(step.path)) == nil
            return switch step.kind {
            case .added: !isMissing && !unlike.contains(step.path)
            case .deleted: isMissing
            case .modified, .renamed: isMissing || !unlike.contains(step.path)
            }
        }
        try await restore(written.map(\.path), to: start, in: root.url)
    }

    // MARK: Pemeriksaan bersama

    private static let documents = "docs/ai"

    /// `.git` di worktree adalah file biasa yang bisa diubah, dihapus, atau diarahkan agent ke worktree lain dari repo ini.
    /// Karena itu file tersebut dibaca sendiri dan harus cocok dengan catatan di `.git` project, yang tidak bisa diubah agent.
    private func verify(_ folder: URL) async throws -> Place {
        let own = try await lines(["rev-parse", "--path-format=absolute", "--git-common-dir", "--show-prefix"], in: root)
        let here = FolderIdentity(folder)
        if folder.path == root.url.path || here != nil && here == FolderIdentity(root.url.resolvingSymlinksInPath()) {
            guard own.dropFirst().allSatisfy(\.isEmpty) else { throw GitIssue.notTheRoot }
            return root
        }
        guard let common = own.first, let here, let pointed = Self.path(in: ".git", of: folder, after: "gitdir: ") else {
            throw Self.foreign(folder)
        }
        let gitDir = URL(fileURLWithPath: common).appendingPathComponent("worktrees").appendingPathComponent(pointed.lastPathComponent)
        guard let registered = FolderIdentity(gitDir), registered == FolderIdentity(pointed),
              let back = Self.path(in: "gitdir", of: gitDir), back.lastPathComponent == ".git",
              FolderIdentity(back.deletingLastPathComponent()) == here else { throw Self.foreign(folder) }
        return Place(url: folder, environment: ["GIT_DIR": gitDir.path, "GIT_WORK_TREE": folder.path])
    }

    private static func foreign(_ folder: URL) -> GitFailure {
        GitFailure(command: "verify", output: "bukan worktree dari repo ini: \(folder.path)")
    }

    /// Path yang ditulis git di sebuah file biasa. Yang relatif dihitung dari `folder`.
    private static func path(in name: String, of folder: URL, after prefix: String = "") -> URL? {
        let file = folder.appendingPathComponent(name)
        guard fileType(at: file) == .typeRegular, let text = try? String(contentsOf: file, encoding: .utf8), text.hasPrefix(prefix) else { return nil }
        let path = text.dropFirst(prefix.count).trimmingCharacters(in: .newlines)
        return path.isEmpty ? nil : URL(fileURLWithPath: path.hasPrefix("/") ? path : "\(folder.path)/\(path)")
    }

    private func branchRef(_ name: String) async throws -> String {
        let ref = "refs/heads/\(name)"
        guard !name.hasPrefix("-"), name != "HEAD", name != "@" else { throw GitFailure(command: "check-ref-format", output: name) }
        try await git(["check-ref-format", ref], in: root)
        return ref
    }

    /// Commit yang sedang terbuka di `folder`, bukan di folder project.
    private func tip(of folder: Place) async throws -> String {
        try await git(["rev-parse", "--verify", "-q", "HEAD^{commit}"], in: folder).text
    }

    private func isMerging(_ folder: Place) async throws -> Bool {
        try await git(["rev-parse", "--verify", "-q", "MERGE_HEAD"], in: folder, accepting: [0, 1]).status == 0
    }

    private func unmerged(in folder: Place, environment: [String: String] = [:]) async throws -> [String] {
        // Bentuknya "mode sha tahap<tab>path", satu baris per tahap.
        let entries = try await names(["ls-files", "-z", "--unmerged"], in: folder, environment: environment)
        return Set(entries.compactMap { $0.split(separator: "\t", maxSplits: 1).last.map(String.init) }).sorted()
    }

    /// File baru yang tidak diabaikan. Repo di dalam repo ditolak: git hanya mencatat nomor commit-nya, sehingga isinya hilang.
    private func untracked(_ scope: [String], in folder: Place, environment: [String: String] = [:]) async throws -> [String] {
        let new = try await names(["ls-files", "-z", "--others", "--exclude-standard", "--"] + scope, in: folder, environment: environment)
        if let nested = new.first(where: { $0.hasSuffix("/") }) {
            throw GitFailure(command: "ls-files", output: "repo di dalam repo: \(nested)")
        }
        return new
    }

    /// File yang tidak dikenal git, termasuk yang diabaikan, di tempat yang akan diisi `paths`.
    private func occupied(_ paths: [String], in folder: Place, environment: [String: String] = [:]) async throws -> [String] {
        var places = Set(paths), seen: Set<Substring> = []
        for path in paths {
            // File bernama `a` juga menghalangi `a/b`.
            var parent = path[...]
            while let slash = parent.lastIndex(of: "/") {
                parent = parent[..<slash]
                guard seen.insert(parent).inserted else { break }
                let type = fileType(at: folder.url.appendingPathComponent(String(parent)))
                if type != nil, type != .typeDirectory { places.insert(String(parent)) }
            }
        }
        var found: Set<String> = []
        for batch in Self.batches(places.sorted()) {
            found.formUnion(try await names(["ls-files", "-z", "--others", "--"] + batch, in: folder, environment: environment))
        }
        return found.sorted()
    }

    /// Path relatif ke file atau symlink di `folder`, tanpa melewati symlink lain. Boleh belum ada.
    private static func isPlain(_ path: String, in folder: URL) -> Bool {
        let parts = path.split(separator: "/", omittingEmptySubsequences: false)
        guard !path.isEmpty, !parts.contains(where: { ["", ".", ".."].contains($0) || $0.lowercased() == ".git" }) else { return false }
        var place = folder
        for part in parts.dropLast() {
            place.appendPathComponent(String(part))
            if fileType(at: place) == .typeSymbolicLink { return false }
        }
        return fileType(at: folder.appendingPathComponent(path)) != .typeDirectory
    }

    // MARK: Membaca keluaran git

    private func status(_ scope: [String], in folder: Place) async throws -> [FileChange] {
        var fields = try await names(["status", "--porcelain=v2", "-z", "--untracked-files=all", "--ignore-submodules=none",
                                      "--find-renames", "--"] + scope, in: folder)[...]
        var changes: [FileChange] = []
        while let entry = fields.popFirst() {
            // Jumlah kolom sebelum path berbeda per jenis baris.
            let columns = ["1": 8, "2": 9, "u": 10, "?": 1][entry.prefix(1)]
            guard let columns else { continue }
            let parts = entry.split(separator: " ", maxSplits: columns, omittingEmptySubsequences: false).map(String.init)
            guard parts.count == columns + 1, let path = parts.last else { throw GitFailure(command: "status", output: entry) }
            if parts[0] == "2" { _ = fields.popFirst() }
            if parts[0] == "?" {
                changes.append(FileChange(path: path, kind: .added,
                                          isSymlink: fileType(at: folder.url.appendingPathComponent(path)) == .typeSymbolicLink))
                continue
            }
            let state = parts[1]
            let kind: FileChange.Kind = parts[0] == "u" ? .modified : state.hasSuffix("D") || state == "D." ? .deleted
                : parts[0] == "2" ? .renamed : state.contains("A") ? .added : .modified
            // Mode di folder; untuk yang dihapus, mode di HEAD.
            let mode = kind == .deleted ? parts[3] : parts[parts[0] == "u" ? 6 : 5]
            changes.append(FileChange(path: path, kind: kind, isSymlink: mode == "120000"))
        }
        return changes
    }

    private typealias Step = (change: FileChange, oldPath: String?)

    private func comparison(from: String, to: String, renames: Bool) async throws -> [Step] {
        try await comparison(tree: head(from), head(to), renames: renames)
    }

    private func comparison(tree from: String, _ to: String, renames: Bool = false) async throws -> [Step] {
        var fields = try await names(["diff-tree", "-r", "-z", "--raw", renames ? "-M" : "--no-renames", from, to], in: root)[...]
        var steps: [Step] = []
        // Bentuknya ":mode mode sha sha X", lalu path. Yang berganti nama membawa path lama dan baru.
        while let head = fields.popFirst() {
            let parts = head.split(separator: " ")
            guard parts.count == 5, let letter = parts[4].first, var path = fields.popFirst() else {
                throw GitFailure(command: "diff-tree", output: head)
            }
            var oldPath: String?
            if letter == "R" {
                guard let new = fields.popFirst() else { throw GitFailure(command: "diff-tree", output: head) }
                (oldPath, path) = (path, new)
            }
            let kind: FileChange.Kind = switch letter { case "A": .added; case "D": .deleted; case "R": .renamed; default: .modified }
            steps.append((FileChange(path: path, kind: kind, isSymlink: (kind == .deleted ? parts[0].dropFirst() : parts[1]) == "120000"), oldPath))
        }
        return steps
    }

    // MARK: Path sebagai data

    private static func literal(_ path: String) -> String { ":(literal)\(path)" }

    private static func leavingOut(_ paths: [String]) -> [String] { paths.map { ":(exclude,literal)\($0)" } }

    /// Dibagi supaya tidak melewati batas panjang argumen. Kosong kalau tidak ada path.
    private static func batches(_ paths: [String]) -> [[String]] {
        var batches: [[String]] = [], size = Int.max / 2
        for path in paths {
            let item = literal(path)
            size += item.utf8.count + 1
            if size > 100_000 {
                batches.append([])
                size = item.utf8.count + 1
            }
            batches[batches.count - 1].append(item)
        }
        return batches
    }

    // MARK: Menjalankan git

    /// Dipakai tes supaya config komputer ini tidak ikut terbaca.
    @TaskLocal static var extraEnvironment: [String: String] = [:]

    private struct Output { let status: Int32, text, log: String }

    private static let program = URL(fileURLWithPath: "/usr/bin/git")
    /// Penjaga terhadap git yang macet, misalnya karena filter yang menunggu jaringan.
    private static let limit = Duration.seconds(600)

    private static let settings = [
        "core.hooksPath=/dev/null", "core.fsmonitor=false", "core.quotepath=false", "commit.gpgSign=false",
        "credential.helper=", "gc.auto=0", "maintenance.auto=false", "rerere.enabled=false", "merge.conflictStyle=merge",
        "advice.detachedHead=false",
    ].flatMap { ["-c", $0] }

    private static var environment: [String: String] {
        let kept: Set = ["GIT_CONFIG_GLOBAL", "GIT_CONFIG_SYSTEM", "GIT_CONFIG_NOSYSTEM", "GIT_AUTHOR_NAME", "GIT_AUTHOR_EMAIL",
                         "GIT_COMMITTER_NAME", "GIT_COMMITTER_EMAIL"]
        var result = ProcessInfo.processInfo.environment.filter { !$0.key.hasPrefix("GIT_") || kept.contains($0.key) }
        // App yang dibuka dari Finder tidak mengenal folder Homebrew, tempat git-lfs biasanya berada.
        result["PATH"] = [result["PATH"] ?? "/usr/bin:/bin:/usr/sbin:/sbin", "/opt/homebrew/bin", "/usr/local/bin"].joined(separator: ":")
        result.merge(["LC_ALL": "C", "GIT_TERMINAL_PROMPT": "0", "GIT_ASKPASS": "", "GIT_SSH_COMMAND": "ssh -oBatchMode=yes",
                      "GIT_EDITOR": ":", "GIT_PAGER": "cat", "GIT_OPTIONAL_LOCKS": "0"]) { $1 }
        return result.merging(extraEnvironment) { $1 }
    }

    /// Untuk perintah yang mengubah repo: juga mematikan program yang namanya baru diketahui dari config.
    @discardableResult
    private func change(_ arguments: [String], in folder: Place, environment: [String: String] = [:],
                        accepting: Set<Int32> = [0]) async throws -> Output {
        let keys = try await names(["config", "-z", "--name-only", "--get-regexp", #"^(hook\..*|merge\..*\.driver)$"#], in: folder,
                                   environment: environment, accepting: [0, 1])
        var overrides: [String: String] = [:]
        for key in keys {
            guard let end = key.lastIndex(of: ".") else { continue }
            if key.hasPrefix("hook.") {
                // `core.hooksPath` tidak berlaku untuk hook yang ditulis di config.
                overrides["\(key[..<end]).enabled"] = "false"
            } else {
                // Penggabung teks bawaan git. File biner menjadi bentrok, bukan kegagalan.
                overrides[key] = "git merge-file --marker-size=%L %A %O %B || exit 1"
            }
        }
        // Lewat lingkungan, karena nama hook boleh berisi "=" yang memotong argumen `-c`.
        var environment = environment
        environment["GIT_CONFIG_COUNT"] = "\(overrides.count)"
        for (index, item) in overrides.enumerated() {
            environment["GIT_CONFIG_KEY_\(index)"] = item.key
            environment["GIT_CONFIG_VALUE_\(index)"] = item.value
        }
        return try await git(arguments, in: folder, environment: environment, accepting: accepting)
    }

    /// Stdout dibaca utuh dan terpisah dari stderr. Akhir baris terakhirnya tidak ikut.
    @discardableResult
    private func git(_ arguments: [String], in folder: Place, environment: [String: String] = [:],
                     accepting: Set<Int32> = [0]) async throws -> Output {
        let process = ManagedProcess(Self.program, ["--no-pager"] + Self.settings + arguments, in: folder.url,
                                     environment: Self.environment.merging(folder.environment) { $1 }.merging(environment) { $1 })
        let collected = Collected()
        do {
            _ = try process.start(onLine: { collected.append($0) }, onErrorLine: { _ in })
        } catch {
            throw GitFailure(command: arguments.joined(separator: " "), output: "\(error)")
        }
        process.closeInput()
        let result = await process.wait(timeout: Self.limit)
        guard !result.timedOut, accepting.contains(result.status) else {
            throw GitFailure(command: arguments.joined(separator: " "), output: result.output)
        }
        return Output(status: result.status, text: String(decoding: collected.data, as: UTF8.self), log: result.output)
    }

    /// Keluaran yang dipisah byte nol.
    private func names(_ arguments: [String], in folder: Place, environment: [String: String] = [:],
                       accepting: Set<Int32> = [0]) async throws -> [String] {
        try await git(arguments, in: folder, environment: environment, accepting: accepting).text
            .split(separator: "\0").map(String.init)
    }

    private func lines(_ arguments: [String], in folder: Place) async throws -> [String] {
        try await git(arguments, in: folder).text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
    }

    /// Identitas pengganti untuk peran yang belum diatur pemilik. Tebakan git dari nama komputer tidak dihitung.
    private func identity(in folder: Place) async throws -> [String: String] {
        var result: [String: String] = [:]
        for role in ["AUTHOR", "COMMITTER"] {
            let known = try await git(["-c", "user.useConfigOnly=true", "var", "GIT_\(role)_IDENT"], in: folder, accepting: [0, 128])
            if known.status == 0 { continue }
            result["GIT_\(role)_NAME"] = "Nail"
            result["GIT_\(role)_EMAIL"] = "nail@localhost"
        }
        return result
    }

    private static func withTemporaryFolder<T>(_ body: (URL) async throws -> T) async throws -> T {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("nail-git-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        return try await body(folder)
    }
}

/// Jenis file tanpa mengikuti symlink. Nil kalau tidak ada.
private func fileType(at url: URL) -> FileAttributeType? {
    (try? FileManager.default.attributesOfItem(atPath: url.path))?[.type] as? FileAttributeType
}

/// Folder yang sama walaupun path-nya ditulis berbeda, seperti /var dan /private/var. Nil untuk symlink dan selain folder.
private struct FolderIdentity: Equatable {
    private let device: dev_t, number: ino_t

    init?(_ url: URL) {
        var info = stat()
        guard lstat(url.path, &info) == 0, info.st_mode & S_IFMT == S_IFDIR else { return nil }
        (device, number) = (info.st_dev, info.st_ino)
    }
}

/// Baris yang dikumpulkan dari thread pembaca, disambung lagi dengan akhir baris di antaranya.
private final class Collected: @unchecked Sendable {
    private let lock = NSLock()
    private var bytes = Data()
    private var isFirst = true

    var data: Data { lock.withLock { bytes } }

    func append(_ line: Data) {
        lock.withLock {
            if !isFirst { bytes.append(UInt8(ascii: "\n")) }
            isFirst = false
            bytes.append(line)
        }
    }
}
