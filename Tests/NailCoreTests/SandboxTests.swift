import Foundation
import Testing
@testable import NailCore

/// Berurutan, karena tiap tes menyalakan banyak proses dan bisa mengganggu tes lain yang bergantung pada waktu.
@Suite(.serialized) struct SandboxTests {
    // MARK: Setelan Claude

    @Test func claudeSettingsAreStrict() throws {
        let limits = SandboxLimits(worktree: URL(fileURLWithPath: "/tidak ada/wt \"é"), gitDirectory: URL(fileURLWithPath: "/tidak ada/p/.git"),
                                   cache: URL(fileURLWithPath: "/tidak ada/cache"), toolFolders: [URL(fileURLWithPath: "/tidak ada/alat")],
                                   sites: ["registry.npmjs.org", "contoh.id"])
        let settings = try #require(JSONSerialization.jsonObject(with: Data(limits.claudeSettings.utf8)) as? [String: Any])
        #expect(settings.keys.sorted() == ["sandbox"])
        var sandbox = try #require(settings["sandbox"] as? [String: Any])
        let files = try #require(sandbox.removeValue(forKey: "filesystem") as? [String: [String]])
        var network = try #require(sandbox.removeValue(forKey: "network") as? [String: Any])
        // Dibandingkan seluruhnya, jadi kunci tambahan juga ketahuan.
        #expect(sandbox as? [String: Bool] == ["enabled": true, "failIfUnavailable": true, "autoAllowBashIfSandboxed": true,
                                               "allowUnsandboxedCommands": false])
        #expect(files == [
            "allowWrite": ["/tidak ada/wt \"é", "/tidak ada/cache"],
            "denyWrite": ["/tidak ada/p/.git"],
            "denyRead": ["~/", "/tidak ada/p", "/Users", "/Volumes"],
            "allowRead": ["/tidak ada/wt \"é", "/tidak ada/p/.git", "/tidak ada/cache", "~/.gitconfig", "/tidak ada/alat"],
        ])
        #expect(network.removeValue(forKey: "allowedDomains") as? [String] == ["registry.npmjs.org", "contoh.id"])
        #expect(network as? [String: Bool] == ["allowLocalBinding": true])
    }

    @Test func toolCachesStayInTheCache() {
        let limits = SandboxLimits(worktree: URL(fileURLWithPath: "/w"), gitDirectory: URL(fileURLWithPath: "/p/.git"),
                                   cache: URL(fileURLWithPath: "/c d"), toolFolders: [], sites: [])
        #expect(limits.environment["npm_config_cache"] != nil && limits.environment["PUB_CACHE"] != nil)
        #expect(limits.environment.values.allSatisfy { $0.hasPrefix("/c d/") })
        // Claude memakai lingkungan yang sama dan tetap butuh HOME aslinya.
        #expect(limits.environment["HOME"] == nil)
    }

    #if os(macOS)
    // MARK: Batas file

    @Test func commandsStayInside() async throws {
        try await withPlace { place in
            let wt = place.limits.worktree.path, project = place.project.path
            await place.allows("echo isi > 'catatan é.txt' && cat 'catatan é.txt'", printing: "isi")
            await place.allows("echo isi > \"$HOME/a\" && echo isi > \"$TMPDIR/b\" && echo isi > \(quoted(place.limits.cache.path))/c")
            await place.allows("cat <<< heredoc; cat <<E\nisi\nE", printing: "heredoc")
            await place.allows("git status --short && git log --oneline && git diff", printing: "catatan")
            #expect(place.read("cache/c") == "isi\n")

            await place.refuses("echo x > \(quoted(place.base.path))/baru.txt")
            await place.refuses("echo x > \(quoted(place.base.path))/lain.txt")
            await place.refuses("echo x > \(quoted(place.other.path))/a.txt")
            await place.refuses("echo x > \(quoted(project))/a.txt")
            await place.refuses("echo x > /private/tmp/nail-tes-\(UUID().uuidString)")
            await place.refuses("cat \(quoted(place.base.path))/lain.txt")
            await place.refuses("cat \(quoted(place.other.path))/a.txt")
            await place.refuses("cat \(quoted(project))/.env")
            await place.refuses("cat \(quoted(project))/a.txt")
            await place.refuses("ls \(quoted(place.base.path))")
            await place.refuses("ls \(quoted(project))")
            await place.refuses("ls \(quoted(place.home))")
            await place.refuses("ls /private/tmp/")
            await place.refuses("git add -A")
            await place.refuses("git -c user.name=Uji -c user.email=uji@contoh.id commit -aqm x --allow-empty")
            await place.refuses("git branch baru")
            await place.refuses("git update-ref -d refs/heads/main")

            // Nama lain untuk file yang sama.
            let secret = "\(project)/.env"
            await place.refuses("ln -s \(quoted(secret)) tautan; cat tautan")
            await place.refuses("ln \(quoted(secret)) keras")
            await place.refuses("cp -c \(quoted(secret)) salinan")
            await place.refuses("cat \(quoted("/System/Volumes/Data" + secret))")
            await place.refuses("cat \(quoted(secret.uppercased()))")

            // Folder yang boleh ditulis tidak bisa diganti symlink, yang akan membuka tujuannya di perintah berikutnya.
            await place.refuses("mv \(quoted(wt)) \(quoted(place.limits.cache.path))/pindah")
            await place.refuses("mv \(quoted(place.limits.cache.path)) pindah")
        }
    }

    @Test func gitFolderCannotBeChanged() async throws {
        try await withPlace { place in
            let git = place.limits.gitDirectory.path
            let own = place.limits.worktree.lastPathComponent, other = place.other.lastPathComponent
            let before = try place.snapshot(of: place.limits.gitDirectory)
            for file in ["worktrees/\(other)/HEAD", "worktrees/\(own)/HEAD", "worktrees/\(own)/index", "worktrees/\(own)/gitdir",
                         "refs/heads/main", "config", "HEAD", "index"] {
                try #require(FileManager.default.fileExists(atPath: "\(git)/\(file)"))
                await place.allows("cat \(quoted("\(git)/\(file)")) > /dev/null")
                await place.refuses("echo x >> \(quoted("\(git)/\(file)"))")
                await place.refuses("rm \(quoted("\(git)/\(file)"))")
                await place.refuses("echo x > ganti; mv ganti \(quoted("\(git)/\(file)"))")
            }
            await place.refuses("echo x > \(quoted("\(git)/hooks/pre-commit"))")
            await place.refuses("mkdir \(quoted("\(git)/hooks/baru"))")
            await place.refuses("echo x > \(quoted("\(git)/worktrees/\(own)/baru"))")
            await place.refuses("chmod 777 \(quoted("\(git)/config"))")

            await place.refuses("ln -s \(quoted(git)) lewat && echo x >> lewat/config")
            await place.refuses("ln -s \(quoted("\(git)/refs/heads/main")) ref && echo x >> ref")
            await place.refuses("ln \(quoted("\(git)/config")) keras")

            await place.refuses("mv \(quoted(git)) \(quoted("\(git)2"))")
            await place.refuses("mv \(quoted(git)) curian")
            await place.refuses("mv \(quoted(place.project.path)) curian")
            await place.refuses("mv \(quoted(place.project.path)) \(quoted(place.project.path + "2"))")
            #expect(try place.snapshot(of: place.limits.gitDirectory) == before)
        }
    }

    /// Kalau folder yang boleh ditulis memuat `.git`, `.git` dan folder induknya tetap tidak bisa diubah atau dipindahkan.
    @Test func gitFolderInsideAWritableFolderIsStillProtected() async throws {
        try await withPlace { place in
            var place = place
            let inside = place.limits.worktree.appendingPathComponent("isi/repo")
            try FileManager.default.createDirectory(at: inside, withIntermediateDirectories: true)
            try FileManager.default.copyItem(at: place.limits.gitDirectory, to: inside.appendingPathComponent(".git"))
            place.limits.gitDirectory = inside.appendingPathComponent(".git")
            await place.allows("echo x > isi/repo/a.txt && cat isi/repo/.git/HEAD", printing: "refs/heads/main")
            await place.refuses("echo x >> isi/repo/.git/config")
            await place.refuses("mv isi/repo/.git isi/repo/lain")
            await place.refuses("mv isi/repo isi/lain")
            await place.refuses("mv isi lain")
        }
    }

    /// Symlink di tempat worktree atau cache tidak pernah membuka tujuannya.
    @Test func replacedFolderOpensNothing() async throws {
        try await withPlace { place in
            var replaced = place
            replaced.limits.cache = place.base.appendingPathComponent("palsu")
            try FileManager.default.createSymbolicLink(at: replaced.limits.cache, withDestinationURL: place.project)
            await replaced.refuses("cat \(quoted(place.project.path))/.env")
            await replaced.refuses("echo x > \(quoted(place.project.path))/a.txt")
            // Folder project memang disebut di `denyRead`, tetapi tidak boleh ada di daftar yang dibuka.
            let settings = try JSONSerialization.jsonObject(with: Data(replaced.limits.claudeSettings.utf8)) as? [String: [String: Any]]
            let files = try #require(settings?["sandbox"]?["filesystem"] as? [String: [String]])
            #expect(!((files["allowRead"] ?? []) + (files["allowWrite"] ?? [])).contains(place.project.path))
        }
    }

    /// Folder induk yang berupa symlink dan huruf besar-kecil yang berbeda tetap menunjuk folder yang sama.
    @Test func pathsAreResolvedFirst() async throws {
        try await withPlace { place in
            let link = place.base.appendingPathComponent("tautan")
            try FileManager.default.createSymbolicLink(at: link, withDestinationURL: place.limits.worktree.deletingLastPathComponent())
            var linked = place
            linked.limits.worktree = link.appendingPathComponent(place.limits.worktree.lastPathComponent)
            await linked.allows("echo isi > lewat.txt; pwd", printing: place.limits.worktree.path)
            #expect(linked.limits.claudeSettings.contains("\"\(place.limits.worktree.path)\""))

            var shouted = place
            shouted.limits.worktree = URL(fileURLWithPath: place.limits.worktree.path.uppercased())
            if FileManager.default.fileExists(atPath: shouted.limits.worktree.path) {
                await shouted.allows("echo isi > besar.txt")
            }
        }
    }

    @Test func quotesInPathsDoNotEscapeTheProfile() async throws {
        for name in ["a\") (allow default) (\"", "b\\", "c\\\") (allow default) (\"", "d\n(allow default)", "e'$(id)`id`", "é ;",
                     "f\"\u{301}) (allow default) (", "g\\\u{301}"] {
            try await withPlace(worktree: name) { place in
                await place.allows("echo isi > a.txt && git status --short", printing: "a.txt")
                await place.refuses("cat \(quoted(place.project.path))/.env")
                await place.refuses("echo x > \(quoted(place.base.path))/baru.txt")
            }
        }
    }

    @Test func toolFoldersAreReadOnly() async throws {
        try await withPlace { place in
            let tool = place.base.appendingPathComponent("alat")
            try FileManager.default.createDirectory(at: tool, withIntermediateDirectories: true)
            try Data("#!/bin/sh\necho alat jalan\n".utf8).write(to: tool.appendingPathComponent("alatku"))
            chmod(tool.appendingPathComponent("alatku").path, 0o755)
            await place.refuses("cat \(quoted(tool.path))/alatku")
            var place = place
            place.limits.toolFolders = [tool]
            await place.allows("\(quoted(tool.path))/alatku", printing: "alat jalan")
            await place.refuses("echo x >> \(quoted(tool.path))/alatku")
        }
    }

    /// Folder alat yang terlalu luas, atau yang bisa diganti agent, tidak membuka apa pun.
    @Test func overlappingToolFoldersOpenNothing() async throws {
        try await withPlace { place in
            let secret = "cat \(quoted(place.project.path))/.env", link = place.limits.worktree.appendingPathComponent("alat")
            try FileManager.default.createSymbolicLink(at: link, withDestinationURL: place.other)
            for tool in [place.base, place.project, URL(fileURLWithPath: place.home), URL(fileURLWithPath: "/"), link] {
                var wide = place
                wide.limits.toolFolders = [tool]
                await wide.refuses(secret)
                await wide.refuses("cat \(quoted(place.other.path))/a.txt")
                #expect(wide.limits.claudeSettings == place.limits.claudeSettings, "\(tool.path)")
            }
        }
    }

    /// Folder induk worktree yang ikut bisa ditulis tidak bisa dipindahkan lalu diganti symlink.
    @Test func parentOfTheWorktreeCannotBeMoved() async throws {
        try await withPlace { place in
            var wide = place
            wide.limits.cache = place.base.appendingPathComponent("luas")
            let trees = wide.limits.cache.appendingPathComponent("pohon")
            wide.limits.worktree = trees.appendingPathComponent("wt")
            try FileManager.default.createDirectory(at: wide.limits.worktree, withIntermediateDirectories: true)
            await wide.allows("echo x > a.txt")
            await wide.refuses("mv \(quoted(trees.path)) \(quoted(trees.path + "2"))")
        }
    }

    @Test func ownersTerminalsAreClosed() async throws {
        try await withPlace { place in
            let owner = posix_openpt(O_RDWR | O_NOCTTY)
            try #require(owner >= 0 && grantpt(owner) == 0 && unlockpt(owner) == 0)
            defer { close(owner) }
            let name = String(cString: try #require(ptsname(owner)))
            let terminal = open(name, O_RDWR | O_NOCTTY)
            try #require(terminal >= 0)
            defer { close(terminal) }
            #expect(write(owner, "ketikan\n", 8) == 8)
            for network in [SandboxNetwork.local, .open] {
                await place.refuses("head -1 < \(name)", network: network)
                await place.refuses("echo x > \(name)", network: network)
            }
            // Terminal buatan perintahnya sendiri tetap jalan.
            await place.allows("/usr/bin/script -q /dev/null /bin/echo jalan", printing: "jalan")
        }
    }

    // MARK: Lingkungan

    @Test func environmentPointsIntoTheCache() async throws {
        try await withPlace { place in
            let cache = place.limits.cache.path
            let result = await place.run("print -r -- \"$HOME|$TMPDIR|$PORT\"; /usr/bin/env", environment: ["PORT": "4321", "HOME": "/salah"])
            #expect(result.output.contains("\(cache)/home|\(cache)/tmp/|4321\n"))
            #expect(result.output.contains("npm_config_cache=\(cache)/"))
        }
    }

    /// `/etc/zprofile` menaruh folder sistem di depan, sehingga alat dengan nama yang sama akan tertukar.
    @Test func suppliedPathKeepsItsOrder() async throws {
        try await withPlace { place in
            let path = "\(place.limits.worktree.path)/al'at:/usr/bin:/bin"
            try FileManager.default.createDirectory(at: place.limits.worktree.appendingPathComponent("al'at"), withIntermediateDirectories: true)
            try Data("#!/bin/sh\necho milik project\n".utf8).write(to: place.limits.worktree.appendingPathComponent("al'at/git"))
            chmod(place.limits.worktree.appendingPathComponent("al'at/git").path, 0o755)
            let result = await place.run("print -r -- \"$PATH\"; git", environment: ["PATH": path])
            #expect(result.output == "\(path)\nmilik project\n")
        }
    }

    @Test func statusAndTimeLimitAreReported() async throws {
        try await withPlace { place in
            #expect(await place.run("exit 7").status == 7)
            let result = await place.run("echo mulai; sleep 20", timeout: .seconds(2))
            #expect(result.timedOut && result.output.contains("mulai"))
        }
    }

    @Test func childrenStopWithTheProcess() async throws {
        try await withPlace { place in
            let port = try freePort()
            let process = sandboxedProcess("/usr/bin/nc -lk 127.0.0.1 \(port) & wait", limits: place.limits, network: .local,
                                           environment: place.environment)
            _ = try process.start { _ in }
            #expect(await eventually { canConnect(to: port) })
            process.stop()
            _ = await process.wait()
            #expect(await eventually { !canConnect(to: port) })
        }
    }

    // MARK: Jaringan

    @Test func onlyOpenNetworkLeavesTheMac() async throws {
        try await withPlace { place in
            // Server di luar sandbox terjangkau dari dalam, dan sebaliknya.
            let port = try freePort()
            let server = ManagedProcess(URL(fileURLWithPath: "/usr/bin/nc"), ["-lk", "127.0.0.1", "\(port)"], in: place.base, environment: [:])
            _ = try server.start { _ in }
            defer { server.stop() }
            #expect(await eventually { canConnect(to: port) })
            for network in [SandboxNetwork.local, .open] {
                await place.allows("/usr/bin/nc -z -G 3 127.0.0.1 \(port)", network: network)
                await place.allows("/usr/bin/nc -z -G 3 localhost \(port)", network: network)
                for address in ["127.0.0.1", "0.0.0.0"] {
                    let own = try freePort()
                    let inside = sandboxedProcess("/usr/bin/nc -lk \(address) \(own)", limits: place.limits, network: network,
                                                  environment: place.environment)
                    _ = try inside.start { _ in }
                    #expect(await eventually { canConnect(to: own) })
                    inside.stop()
                    _ = await inside.wait()
                }
            }

            // 192.0.2.1 tidak dirutekan. Penolakan sandbox langsung terlihat, sedangkan jaringan biasa menunggu atau tersambung.
            let connect = "zmodload zsh/net/tcp; ztcp 192.0.2.1 80"
            let clock = ContinuousClock.now
            await place.refuses(connect, network: .local)
            #expect(ContinuousClock.now - clock < .seconds(3))
            await place.refuses("/sbin/ping -c 1 -t 1 192.0.2.1", network: .local)
            let open = await place.run(connect, network: .open, timeout: .seconds(2))
            #expect(!open.output.localizedCaseInsensitiveContains("operation not permitted"))

            // Nama situs juga tidak ditanyakan ke luar: pertanyaannya sendiri bisa membawa data.
            let resolver = "zmodload zsh/net/socket; zsocket /private/var/run/mDNSResponder"
            await place.refuses(resolver, network: .local)
            await place.allows(resolver, network: .open)
        }
    }

    // MARK: Jalan keluar lain

    @Test func otherProgramsCannotBeUsedToGetOut() async throws {
        try await withPlace { place in
            let label = "nail-tes-\(UUID().uuidString)", escaped = place.base.appendingPathComponent("kabur").path
            defer { launchctl("remove", label) }
            let plist = """
                <?xml version="1.0" encoding="UTF-8"?><plist version="1.0"><dict><key>Label</key><string>\(label)</string>\
                <key>ProgramArguments</key><array><string>/usr/bin/touch</string><string>\(escaped)</string></array>\
                <key>RunAtLoad</key><true/></dict></plist>
                """
            try Data(plist.utf8).write(to: place.limits.worktree.appendingPathComponent("j.plist"))
            for network in [SandboxNetwork.local, .open] {
                // launchd menjalankan tugasnya di luar sandbox. Pesannya bukan "not permitted", jadi yang diperiksa akibatnya.
                await place.fails("/bin/launchctl submit -l \(label) -- /usr/bin/touch \(quoted(escaped))", network: network)
                await place.fails("/bin/launchctl bootstrap gui/$UID j.plist", network: network)
                await place.fails("/bin/launchctl setenv NAIL_TES x", network: network)
                await place.fails("/usr/bin/open -g -j /System/Applications/Calculator.app", network: network)
                await place.fails("/usr/bin/osascript -e 'tell application \"Finder\" to count windows'", network: network)
                await place.fails("echo x | /usr/bin/pbcopy", network: network)
                await place.refuses("/usr/bin/crontab -l", network: network)
                await place.refuses("kill -0 \(getpid())", network: network)

                // Soket di luar cache bisa milik Docker atau ssh-agent, yang bekerja di luar sandbox.
                let socket = place.base.appendingPathComponent("s-\(network)").path
                let server = ManagedProcess(URL(fileURLWithPath: "/usr/bin/nc"), ["-lkU", socket], in: place.base, environment: [:])
                _ = try server.start { _ in }
                defer { server.stop() }
                #expect(await eventually { FileManager.default.fileExists(atPath: socket) })
                await place.refuses("zmodload zsh/net/socket; zsocket \(quoted(socket))", network: network)
                await place.allows("zmodload zsh/net/socket; zsocket -l soket && zsocket soket; r=$?; rm soket; exit $r", network: network)
            }
            try await Task.sleep(for: .milliseconds(500))
            #expect(!FileManager.default.fileExists(atPath: escaped))
            #expect(launchctl("list", label) != 0)
        }
    }

    // MARK: Alat project

    @Test(.enabled(if: node != nil)) func nodeAndNpmWork() async throws {
        try await withPlace { place in
            try place.write(#"{"name":"uji","version":"1.0.0","scripts":{"test":"node --test"}}"#, to: "package.json")
            try place.write("""
                const http = require('node:http'), { test } = require('node:test'), assert = require('node:assert');
                test('server', async () => {
                  const s = http.createServer((q, r) => r.end('ok'));
                  await new Promise(d => s.listen(0, d));
                  assert.equal(await (await fetch(`http://localhost:${s.address().port}`)).text(), 'ok');
                  s.close(); s.closeAllConnections();
                });
                """, to: "a.test.js")
            let path = ["PATH": "\(node!):/usr/bin:/bin:/usr/sbin:/sbin"]
            let result = await place.run("npm test", environment: path, timeout: .seconds(60))
            #expect(result.succeeded && result.output.contains("pass 1"), "\(result.output)")
            #expect(FileManager.default.fileExists(atPath: "\(place.limits.cache.path)/npm"))

            // Tanpa FSEvents, server pengembangan berhenti dengan EMFILE.
            let watch = """
                node -e 'const fs=require("fs");fs.watch(".",{recursive:true},()=>{console.log("terlihat");process.exit()});\
                setInterval(()=>fs.writeFileSync("w","x"),200)'
                """
            #expect(await place.run(watch, network: .open, environment: path).output.contains("terlihat"))
        }
    }

    @Test func swiftBuilds() async throws {
        try await withPlace { place in
            try place.write("""
                // swift-tools-version:6.0
                import PackageDescription
                let package = Package(name: "uji", targets: [.executableTarget(name: "uji")])
                """, to: "Package.swift")
            try place.write("import Foundation\nprint(\"jalan\", NSHomeDirectory())", to: "Sources/uji/main.swift")
            let developer = ProcessInfo.processInfo.environment["DEVELOPER_DIR"].map { ["DEVELOPER_DIR": $0] } ?? [:]
            let result = await place.run("swift build --disable-sandbox && .build/debug/uji", environment: developer, timeout: .seconds(120))
            #expect(result.succeeded && result.output.contains("jalan \(place.limits.cache.path)/home"), "\(result.output)")
        }
    }
    #endif
}

#if os(macOS)
/// Project dengan dua worktree di bawah home, seperti letaknya nanti.
private struct Place {
    let base: URL, project: URL, other: URL
    var limits: SandboxLimits
    let home = FileManager.default.homeDirectoryForCurrentUser.path
    let environment = ["PATH": "/usr/bin:/bin:/usr/sbin:/sbin", "LANG": "en_US.UTF-8"]

    func run(_ command: String, network: SandboxNetwork = .local, environment extra: [String: String] = [:],
             timeout: Duration = .seconds(30)) async -> ProcessResult {
        await runSandboxed(command, limits: limits, network: network, environment: environment.merging(extra) { $1 }, timeout: timeout)
    }

    func allows(_ command: String, printing text: String = "", network: SandboxNetwork = .local,
                sourceLocation: SourceLocation = #_sourceLocation) async {
        let result = await run(command, network: network)
        #expect(result.succeeded && (text.isEmpty || result.output.contains(text)), "\(command): \(result)", sourceLocation: sourceLocation)
    }

    /// Perintahnya benar-benar berjalan, lalu gagal karena ditolak sandbox, bukan karena salah tulis atau filenya tidak ada.
    func refuses(_ command: String, network: SandboxNetwork = .local, sourceLocation: SourceLocation = #_sourceLocation) async {
        let result = await run("echo mulai; \(command)", network: network)
        // Hanya yang tercetak setelah perintahnya mulai yang dihitung.
        let output = result.output.components(separatedBy: "mulai\n").dropFirst().joined()
        #expect(!result.succeeded && !result.timedOut && output.localizedCaseInsensitiveContains("operation not permitted"),
                "\(command): \(result)", sourceLocation: sourceLocation)
    }

    /// Untuk program yang tidak menyebut alasannya. Programnya harus ada dan bisa dijalankan.
    func fails(_ command: String, network: SandboxNetwork, sourceLocation: SourceLocation = #_sourceLocation) async {
        let result = await run("echo mulai; \(command)", network: network)
        #expect(result.output.hasPrefix("mulai\n") && !result.timedOut && ![0, 126, 127].contains(result.status),
                "\(command): \(result)", sourceLocation: sourceLocation)
    }

    func read(_ path: String) -> String? { try? String(contentsOf: base.appendingPathComponent(path), encoding: .utf8) }

    func write(_ text: String, to path: String) throws {
        let file = limits.worktree.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: file)
    }

    func snapshot(of folder: URL) throws -> [String: Data] {
        var files: [String: Data] = [:]
        for path in try FileManager.default.subpathsOfDirectory(atPath: folder.path) {
            files[path] = FileManager.default.contents(atPath: folder.appendingPathComponent(path).path) ?? Data()
        }
        return files
    }
}

private func withPlace(worktree name: String = "wt", _ body: (Place) async throws -> Void) async throws {
    let files = FileManager.default
    let base = files.homeDirectoryForCurrentUser.resolvingSymlinksInPath().appendingPathComponent(".nail-tes-\(UUID().uuidString)")
    defer { try? files.removeItem(at: base) }
    let project = base.appendingPathComponent("proyek"), trees = base.appendingPathComponent("Application Support")
    let worktree = trees.appendingPathComponent(name), other = trees.appendingPathComponent("lain")
    for folder in [project, trees] { try files.createDirectory(at: folder, withIntermediateDirectories: true) }
    for file in ["proyek/a.txt", "lain.txt"] { try Data("awal\n".utf8).write(to: base.appendingPathComponent(file)) }
    let environment = ["PATH": "/usr/bin:/bin", "GIT_CONFIG_GLOBAL": "/dev/null", "GIT_CONFIG_SYSTEM": "/dev/null", "HOME": base.path]
    func git(_ arguments: String...) async throws {
        let result = await ManagedProcess.run(URL(fileURLWithPath: "/usr/bin/git"), arguments, in: project, environment: environment,
                                              timeout: .seconds(30))
        try #require(result.succeeded, "\(result.output)")
    }
    try await git("init", "-q", "-b", "main")
    try await git("add", ".")
    try await git("-c", "user.name=Uji", "-c", "user.email=uji@contoh.id", "commit", "-qm", "awal")
    try await git("worktree", "add", "-q", "-b", "t1", worktree.path)
    try await git("worktree", "add", "-q", "-b", "t2", other.path)
    try Data("RAHASIA=1\n".utf8).write(to: project.appendingPathComponent(".env"))
    try await body(Place(base: base, project: project, other: other, limits: SandboxLimits(
        worktree: worktree, gitDirectory: project.appendingPathComponent(".git"), cache: base.appendingPathComponent("cache"),
        toolFolders: [], sites: [])))
}

/// Folder berisi node dan npm. Tidak ada di setiap Mac, jadi tesnya dilewati kalau tidak ditemukan.
private let node = ["/opt/homebrew/bin", "/usr/local/bin"].first {
    FileManager.default.isExecutableFile(atPath: "\($0)/node") && FileManager.default.isExecutableFile(atPath: "\($0)/npm")
}

private func quoted(_ text: String) -> String { "'\(text.replacingOccurrences(of: "'", with: "'\\''"))'" }

@discardableResult private func launchctl(_ arguments: String...) -> Int32 {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/bin/launchctl")
    process.arguments = arguments
    process.standardOutput = FileHandle.nullDevice
    process.standardError = FileHandle.nullDevice
    guard (try? process.run()) != nil else { return -1 }
    process.waitUntilExit()
    return process.terminationStatus
}

private func address(_ port: UInt16) -> sockaddr_in {
    var address = sockaddr_in()
    address.sin_family = sa_family_t(AF_INET)
    address.sin_port = port.bigEndian
    address.sin_addr.s_addr = inet_addr("127.0.0.1")
    return address
}

private func withSocket<T>(_ port: UInt16, _ body: (Int32, UnsafeMutablePointer<sockaddr>, inout socklen_t) -> T) -> T {
    let descriptor = socket(AF_INET, SOCK_STREAM, 0)
    defer { close(descriptor) }
    var address = address(port), size = socklen_t(MemoryLayout<sockaddr_in>.size)
    return withUnsafeMutablePointer(to: &address) {
        $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { body(descriptor, $0, &size) }
    }
}

private func freePort() throws -> UInt16 {
    let port = withSocket(0) { descriptor, address, size -> UInt16 in
        guard bind(descriptor, address, size) == 0, getsockname(descriptor, address, &size) == 0 else { return 0 }
        return address.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { UInt16(bigEndian: $0.pointee.sin_port) }
    }
    try #require(port != 0)
    return port
}

private func canConnect(to port: UInt16) -> Bool { withSocket(port) { connect($0, $1, $2) == 0 } }

private func eventually(_ condition: () -> Bool) async -> Bool {
    let end = ContinuousClock.now + .seconds(8)
    while ContinuousClock.now < end {
        if condition() { return true }
        try? await Task.sleep(for: .milliseconds(20))
    }
    return condition()
}
#endif
