import Foundation

/// Yang boleh disentuh satu ticket. Agent dan perintah project memakai batas yang sama.
///
/// `worktree` dan `cache` harus folder sungguhan buatan Nail. Kalau salah satunya diganti symlink, tujuannya tidak ikut terbuka.
public struct SandboxLimits: Sendable, Equatable {
    public var worktree: URL
    /// `.git` project; hanya dibaca.
    public var gitDirectory: URL
    /// Milik Nail untuk satu project, dipakai bersama semua ticketnya.
    public var cache: URL
    public var toolFolders: [URL]
    public var sites: [String]

    public init(worktree: URL, gitDirectory: URL, cache: URL, toolFolders: [URL], sites: [String]) {
        self.worktree = worktree
        self.gitDirectory = gitDirectory
        self.cache = cache
        self.toolFolders = toolFolders
        self.sites = sites
    }

    /// Isi `--settings` untuk Claude.
    public var claudeSettings: String {
        let worktree = Self.owned(worktree), git = Self.resolved(gitDirectory), cache = Self.owned(cache)
        let settings: [String: Any] = ["sandbox": [
            "enabled": true,
            "failIfUnavailable": true,
            "autoAllowBashIfSandboxed": true,
            "allowUnsandboxedCommands": false,
            "filesystem": [
                "allowWrite": [worktree, cache],
                "denyWrite": [git],
                // Project di disk lain tidak berada di bawah home.
                "denyRead": ["~/", (git as NSString).deletingLastPathComponent, "/Users", "/Volumes"],
                "allowRead": [worktree, git, cache, "~/.gitconfig"] + openTools,
            ],
            "network": ["allowedDomains": sites, "allowLocalBinding": true],
        ] as [String: Any]]
        // Isinya hanya teks, daftar teks, dan benar/salah, jadi selalu bisa diubah menjadi JSON.
        let data = try! JSONSerialization.data(withJSONObject: settings, options: [.sortedKeys, .withoutEscapingSlashes])
        return String(decoding: data, as: UTF8.self)
    }

    /// Letak cache tiap alat, semuanya di bawah `cache`. Berlaku untuk Claude dan perintah project, jadi tanpa `HOME`:
    /// Claude tetap butuh yang asli.
    public var environment: [String: String] {
        let cache = Self.owned(cache)
        return [
            "npm_config_cache": "npm", "npm_config_store_dir": "pnpm", "YARN_CACHE_FOLDER": "yarn", "YARN_GLOBAL_FOLDER": "yarn-berry",
            "COREPACK_HOME": "corepack", "PUB_CACHE": "pub", "GRADLE_USER_HOME": "gradle", "CLANG_MODULE_CACHE_PATH": "clang",
            "XDG_CACHE_HOME": "xdg",
        ].mapValues { "\(cache)/\($0)" }
    }

    /// Folder alat yang dibuka. Yang memuat home atau project, atau yang berada di dalam project, worktree, atau cache, dilewati:
    /// membukanya ikut membuka `.env` pemilik, dan yang berada di tempat agent menulis bisa diganti symlink.
    fileprivate var openTools: [String] {
        let writable = [Self.owned(worktree), Self.owned(cache)]
        let project = (Self.resolved(gitDirectory) as NSString).deletingLastPathComponent
        let home = Self.resolved(FileManager.default.homeDirectoryForCurrentUser)
        // Disk Mac biasanya tidak membedakan huruf besar dan kecil.
        func contains(_ folder: String, _ path: String) -> Bool {
            "\(path.lowercased())/".hasPrefix(folder == "/" ? "/" : "\(folder.lowercased())/")
        }
        return toolFolders.compactMap { tool in
            let real = Self.resolved(tool)
            guard ![home, project].contains(where: { contains(real, $0) }), !writable.contains(where: { contains(real, $0) }),
                  !(writable + [project]).contains(where: { contains($0, real) }) else { return nil }
            // Setiap folder di jalurnya diperiksa, karena symlink di worktree bisa menunjuk ke luar.
            var folder = tool.standardizedFileURL
            while folder.path != "/" {
                if writable.contains(where: { contains($0, Self.owned(folder)) }) { return nil }
                folder.deleteLastPathComponent()
            }
            return real
        }
    }

    /// Path aslinya. Sandbox mencocokkan path setelah symlink diselesaikan, jadi `/tmp` tidak pernah cocok tetapi `/private/tmp` cocok.
    /// Bagian yang belum ada dibiarkan apa adanya.
    fileprivate static func resolved(_ url: URL) -> String {
        if let real = realpath(url.path, nil) {
            defer { free(real) }
            return String(cString: real)
        }
        return url.path == "/" ? "/" : join(resolved(url.deletingLastPathComponent()), url.lastPathComponent)
    }

    /// Seperti `resolved`, tetapi folder itu sendiri tidak diikuti kalau berupa symlink. Agent bisa menaruh symlink di tempat
    /// folder yang boleh ditulisnya, dan mengikutinya akan membuka tujuannya.
    fileprivate static func owned(_ url: URL) -> String {
        var info = stat()
        guard lstat(url.path, &info) == 0, info.st_mode & S_IFMT == S_IFLNK else { return resolved(url) }
        return join(resolved(url.deletingLastPathComponent()), url.lastPathComponent)
    }

    private static func join(_ folder: String, _ name: String) -> String { folder == "/" ? "/\(name)" : "\(folder)/\(name)" }
}

/// `local` hanya mencapai Mac ini. `open` tidak dibatasi, karena `sandbox-exec` tidak bisa menyaring nama situs.
public enum SandboxNetwork: Sendable { case local, open }

#if os(macOS)
/// Menjalankan perintah project sampai selesai. Untuk perintah yang bisa meninggalkan server, pakai `sandboxedProcess` lalu `stop()`.
public func runSandboxed(_ command: String, limits: SandboxLimits, network: SandboxNetwork,
                         environment: [String: String], timeout: Duration?) async -> ProcessResult {
    let process = sandboxedProcess(command, limits: limits, network: network, environment: environment)
    return await withTaskCancellationHandler {
        // Yang gagal mulai sudah tercatat sebagai hasilnya.
        _ = try? process.start { _ in }
        process.closeInput()
        return await process.wait(timeout: timeout)
    } onCancel: {
        process.stop()
    }
}

/// `environment` tidak disaring, jadi pemanggil hanya mengisi yang boleh dibaca kode project.
/// `HOME` dan folder sementaranya selalu dialihkan ke cache.
public func sandboxedProcess(_ command: String, limits: SandboxLimits, network: SandboxNetwork,
                             environment: [String: String]) -> ManagedProcess {
    // Di dalam sandbox, folder cache itu sendiri tidak bisa dibuat. Kalau gagal di sini, perintahnya yang gagal.
    try? FileManager.default.createDirectory(at: limits.cache, withIntermediateDirectories: true)
    let cache = SandboxLimits.owned(limits.cache)
    let forced = [
        "HOME": "\(cache)/home",
        // Foundation mencari home dari akun pengguna, bukan dari `HOME`.
        "CFFIXED_USER_HOME": "\(cache)/home",
        "TMPDIR": "\(cache)/tmp/",
        // zsh menaruh isi `<<` di sini, dan tidak melihat `TMPDIR`.
        "TMPPREFIX": "\(cache)/tmp/zsh",
    ]
    // Dibuat dari dalam sandbox, supaya symlink yang ditaruh di cache tidak membawa Nail menulis ke tempat lain.
    var script = "/bin/mkdir -p -- \"$HOME\" \"$TMPDIR\"\n"
    // `/etc/zprofile` memindahkan folder sistem ke depan PATH, sehingga alat pilihan pemilik bisa tertukar.
    if let path = environment["PATH"] { script += "PATH='\(path.replacingOccurrences(of: "'", with: "'\\''", options: .literal))'\n" }
    return ManagedProcess(URL(fileURLWithPath: "/usr/bin/sandbox-exec"),
                          ["-p", profile(limits, network), "/bin/zsh", "-lc", script + command],
                          in: URL(fileURLWithPath: SandboxLimits.owned(limits.worktree)),
                          environment: environment.merging(limits.environment) { $1 }.merging(forced) { $1 })
}

/// Profil Seatbelt. Semua ditolak kecuali yang disebut, dan aturan terakhir yang cocok yang berlaku.
/// Layanan sistem yang tidak disebut ikut tertutup: launchd, membuka app, AppleScript, Keychain, dan clipboard.
private func profile(_ limits: SandboxLimits, _ network: SandboxNetwork) -> String {
    let worktree = SandboxLimits.owned(limits.worktree), cache = SandboxLimits.owned(limits.cache)
    let git = SandboxLimits.resolved(limits.gitDirectory), tools = limits.openTools
    let project = (git as NSString).deletingLastPathComponent
    let home = SandboxLimits.resolved(FileManager.default.homeDirectoryForCurrentUser)
    let writable = filter("subpath", [worktree, cache])

    return """
        (version 1)
        (deny default)
        (allow process-fork process-exec)
        (allow signal process-info* (target same-sandbox))
        (allow sysctl-read)
        (allow ipc-posix-shm* ipc-posix-sem*)
        (allow pseudo-tty)
        (allow mach-lookup
            (global-name "com.apple.system.opendirectoryd.libinfo")
            (global-name "com.apple.system.notification_center")
            (global-name "com.apple.system.logger")
            (global-name "com.apple.logd"))

        ; Di luar home, folder project, disk lain, dan folder sementara bersama, isinya milik sistem dan boleh dibaca.
        (allow file-read*)
        (deny file-read* \(filter("subpath", [home, project, "/Users", "/Volumes", "/private/tmp", "/private/var/tmp", "/private/var/folders"])))
        ; Terminal, port serial, disk mentah, dan lalu lintas jaringan bisa dibaca setiap program milik pengguna yang sama.
        ; Ketikan pemilik, termasuk password, ada di terminalnya.
        (deny file-read* (regex #"^/dev/(ttys[0-9]|pty|tty\\.|cu\\.|bpf|r?disk|console|auditpipe)"))
        ; Git dan Swift memeriksa setiap folder induk. Ini tidak membuka daftar isinya.
        (allow file-read-metadata \(filter("literal", ["/private/tmp"] + ([worktree, cache, git] + tools).flatMap(ancestors))))
        (allow file-read* \(filter("subpath", [git] + tools)))
        (allow file-read* file-write* file-link \(writable))
        (allow network-bind network-inbound network-outbound \(writable))
        ; Penghubung Swift tidak melihat TMPDIR dan memakai /tmp. Folder ini bersama: di jaringan terbuka, FSEvents
        ; memperlihatkan namanya, jadi build Swift project lain bisa dibaca dan diubah.
        (allow file-read* file-write* (regex #"^/private/tmp/TemporaryDirectory\\.[A-Za-z0-9]+(/|$)"))

        (allow file-write-data file-ioctl
            (literal "/dev/null") (literal "/dev/zero") (literal "/dev/tty") (literal "/dev/ptmx") (literal "/dev/dtracehelper")
            (literal "/dev/stdout") (literal "/dev/stderr") (subpath "/dev/fd"))
        ; Hanya terminal yang dibuat perintah ini, bukan terminal pemilik.
        (allow file-read* file-write* file-ioctl
            (require-all (regex #"^/dev/ttys[0-9]+$") (extension "com.apple.sandbox.pty")))

        ; Yang dipindahkan atau diganti symlink akan membuka tujuannya di perintah berikutnya.
        (deny file-write-create file-write-unlink \(filter("literal", [worktree, cache])))
        (deny file-write* file-link \(filter("subpath", [git])))
        (deny file-write-unlink \(filter("literal", [git, worktree, cache].flatMap(ancestors))))

        \(rules(for: network))
        """
}

private func rules(for network: SandboxNetwork) -> String {
    switch network {
    case .local:
        // Tanpa mDNSResponder: nama situs yang ditanyakan ke luar sudah bisa membawa data. "localhost" tetap dikenal.
        """
        (allow network-bind (local ip "*:*"))
        (allow network-inbound (local ip "localhost:*"))
        (allow network-outbound (remote ip "localhost:*"))
        """
    case .open:
        // Server pengembangan butuh FSEvents untuk melihat perubahan file; tanpa itu Node berhenti dengan EMFILE.
        """
        (allow network-bind network-inbound (local ip "*:*"))
        (allow network-outbound (remote ip "*:*") (literal "/private/var/run/mDNSResponder"))
        (allow mach-lookup (global-name "com.apple.trustd.agent") (global-name "com.apple.FSEvents"))
        """
    }
}

private func filter(_ kind: String, _ paths: [String]) -> String {
    paths.map { path in
        // Tanpa `.literal`, tanda kutip yang diikuti aksen dianggap huruf lain dan terlewat.
        let escaped = path.replacingOccurrences(of: "\\", with: "\\\\", options: .literal)
            .replacingOccurrences(of: "\"", with: "\\\"", options: .literal)
        return "(\(kind) \"\(escaped)\")"
    }.joined(separator: " ")
}

/// Semua folder di atas `path`, sampai akar disk.
private func ancestors(_ path: String) -> [String] {
    var folders: [String] = [], folder = path
    while folder != "/", !folder.isEmpty {
        folder = (folder as NSString).deletingLastPathComponent
        folders.append(folder)
    }
    return folders
}
#endif
