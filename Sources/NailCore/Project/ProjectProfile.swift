import Foundation

/// Cara satu project dipasang, dites, dan dijalankan. Ditebak dari isinya, lalu disetujui pemilik.
public struct ProjectProfile: Codable, Equatable, Sendable {
    /// Kosong berarti tidak ada.
    public var setup: String, test: String, run: String
    /// Situs yang boleh dibuka agent.
    public var sites: [String]
    /// Relatif terhadap project. Disalin ke setiap worktree, dan tidak pernah masuk commit.
    public var copiedFiles: [String]
    public var toolFolders: [String]
    /// Glob: `*` tidak melewati `/`, `**` melewatinya.
    public var testPatterns: [String]
    public var testsOneByOne: Bool

    public init(setup: String = "", test: String = "", run: String = "", sites: [String] = [], copiedFiles: [String] = [],
                toolFolders: [String] = [], testPatterns: [String] = ProjectProfile.usualTestPatterns, testsOneByOne: Bool = false) {
        (self.setup, self.test, self.run) = (setup, test, run)
        (self.sites, self.copiedFiles, self.toolFolders) = (sites, copiedFiles, toolFolders)
        (self.testPatterns, self.testsOneByOne) = (testPatterns, testsOneByOne)
    }

    public static let usualTestPatterns = ["**/*.test.*", "**/*.spec.*", "**/__tests__/**", "**/test/**", "**/tests/**", "**/Tests/**",
                                              "**/*_test.*", "**/*_spec.*", "**/test_*.*"]

    // MARK: Tebakan

    public static func guess(at root: URL) -> ProjectProfile {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let path = ProcessInfo.processInfo.environment["PATH"]?.split(separator: ":").map(String.init) ?? []
        // App yang dibuka dari Finder tidak melihat PATH milik shell.
        return guess(at: root, programs: path + ["\(home)/flutter/bin", "\(home)/development/flutter/bin", "\(home)/fvm/default/bin",
                                                 "/opt/homebrew/bin", "/usr/local/bin"])
    }

    /// Jenis project yang dikenali, mis. "Node". Nil kalau isiannya harus ditulis pemilik.
    public static func kind(at root: URL) -> String? {
        [("package.json", "Node"), ("pubspec.yaml", "Flutter"), ("Package.swift", "Swift")]
            .first { FileManager.default.fileExists(atPath: root.appendingPathComponent($0.0).path) }?.1
    }

    static func guess(at root: URL, programs: [String]) -> ProjectProfile {
        func has(_ name: String) -> Bool { FileManager.default.fileExists(atPath: root.appendingPathComponent(name).path) }
        if has("package.json") { return node(at: root, has: has) }
        if has("pubspec.yaml") {
            let flutter = programs.map { URL(fileURLWithPath: "\($0)/flutter") }
                .first { FileManager.default.isExecutableFile(atPath: $0.path) }?.resolvingSymlinksInPath()
            return ProjectProfile(setup: "flutter pub get", test: "flutter test", run: "flutter run -d web-server --web-port $PORT",
                                  sites: ["pub.dev", "storage.googleapis.com"],
                                  toolFolders: flutter.map { [$0.deletingLastPathComponent().deletingLastPathComponent().path] } ?? [])
        }
        if has("Package.swift") {
            // SwiftPM memakai sandbox sendiri, yang tidak bisa berjalan di dalam sandbox Nail.
            return ProjectProfile(setup: "swift package --disable-sandbox resolve", test: "swift test --disable-sandbox", sites: ["github.com"])
        }
        return ProjectProfile()
    }

    private static func node(at root: URL, has: (String) -> Bool) -> ProjectProfile {
        struct Package: Decodable { var scripts: [String: String]? }
        let scripts = (try? Data(contentsOf: root.appendingPathComponent("package.json")))
            .flatMap { try? JSONDecoder().decode(Package.self, from: $0) }?.scripts ?? [:]
        var profile = ProjectProfile(sites: ["registry.npmjs.org"])
        let tool: String
        if has("pnpm-lock.yaml") {
            (tool, profile.setup) = ("pnpm", "pnpm install --frozen-lockfile")
        } else if has("yarn.lock") {
            // Yarn baru memakai nama pilihan yang berbeda, dan menandai projectnya dengan file ini.
            (tool, profile.setup) = ("yarn", has(".yarnrc.yml") ? "yarn install --immutable" : "yarn install --frozen-lockfile")
            profile.sites.append("registry.yarnpkg.com")
        } else {
            (tool, profile.setup) = ("npm", has("package-lock.json") ? "npm ci" : "npm install")
        }
        // Isian bawaan `npm init` selalu gagal, jadi dianggap tidak ada tes.
        if let test = scripts["test"], !test.contains("no test specified") { profile.test = "\(tool) test" }
        if scripts["dev"] != nil { profile.run = "\(tool) run dev" } else if scripts["start"] != nil { profile.run = "\(tool) start" }
        return profile
    }

    // MARK: Aturan

    public func isTestFile(_ path: String) -> Bool {
        let folders = path.split(separator: "/")
        return testPatterns.contains { Self.matches($0.split(separator: "/")[...], folders[...]) }
    }

    private static func matches(_ pattern: ArraySlice<Substring>, _ path: ArraySlice<Substring>) -> Bool {
        guard let first = pattern.first else { return path.isEmpty }
        if first == "**" {
            // Di akhir pola, `**` berarti isi folder itu, bukan foldernya sendiri.
            if pattern.count == 1 { return !path.isEmpty }
            return (path.startIndex...path.endIndex).contains { matches(pattern.dropFirst(), path[$0...]) }
        }
        guard let name = path.first, matches(name: name, first) else { return false }
        return matches(pattern.dropFirst(), path.dropFirst())
    }

    private static func matches(name: Substring, _ pattern: Substring) -> Bool {
        let pieces = pattern.split(separator: "*", omittingEmptySubsequences: false)
        guard pieces.count > 1 else { return name == pattern }
        guard name.hasPrefix(pieces[0]) else { return false }
        var rest = name.dropFirst(pieces[0].count)
        for piece in pieces.dropFirst().dropLast() where !piece.isEmpty {
            guard let found = rest.range(of: piece) else { return false }
            rest = rest[found.upperBound...]
        }
        return rest.hasSuffix(pieces.last!)
    }

    /// False kalau bukan nama host yang sah. Alamat, port, dan tanda `*` ditolak supaya izinnya tidak lebih luas dari yang dibaca pemilik.
    public mutating func allow(site: String) -> Bool {
        let site = site.lowercased(), labels = site.split(separator: ".", omittingEmptySubsequences: false)
        let letters = Set("abcdefghijklmnopqrstuvwxyz"), allowed = letters.union("0123456789-")
        guard site.count <= 253, labels.count > 1, labels.last?.contains(where: letters.contains) == true,
              labels.allSatisfy({ (1...63).contains($0.count) && $0.allSatisfy(allowed.contains) && $0.first != "-" && $0.last != "-" })
        else { return false }
        if !sites.contains(site) { sites.append(site) }
        return true
    }

    /// Alasan sebuah file tidak bisa ikut disalin ke worktree. Nil kalau bisa.
    public func issue(copying path: String, in root: URL) -> String? {
        let parts = path.split(separator: "/", omittingEmptySubsequences: false)
        guard !path.isEmpty, !parts.contains(where: { ["", ".", ".."].contains($0) }) else { return "File harus berada di dalam project." }
        guard parts[0].lowercased() != ".git" else { return "Isi folder .git tidak bisa disalin." }
        let file = root.appendingPathComponent(path)
        guard file.resolvingSymlinksInPath().path.hasPrefix(root.resolvingSymlinksInPath().path + "/") else {
            return "File ini menunjuk ke luar project."
        }
        var isFolder: ObjCBool = false
        guard FileManager.default.fileExists(atPath: file.path, isDirectory: &isFolder) else { return "File ini tidak ditemukan." }
        return isFolder.boolValue ? "Pilih file, bukan folder." : nil
    }
}
