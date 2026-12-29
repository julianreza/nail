import Foundation
import Testing
@testable import NailCore

@Suite struct ProjectProfileTests {
    private func project(_ files: [String: String]) throws -> URL {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("profil \(UUID().uuidString)")
        for (path, text) in files {
            let file = root.appendingPathComponent(path)
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(text.utf8).write(to: file)
        }
        return root
    }

    @Test func guessesNodeFlutterAndSwift() throws {
        let scripts = #"{"scripts":{"test":"vitest","dev":"vite","start":"node ."}}"#
        func guess(_ files: [String: String], programs: [String] = []) throws -> ProjectProfile {
            let root = try project(files)
            defer { try? FileManager.default.removeItem(at: root) }
            return .guess(at: root, programs: programs)
        }
        let npm = try guess(["package.json": scripts, "package-lock.json": "{}"])
        #expect([npm.setup, npm.test, npm.run] == ["npm ci", "npm test", "npm run dev"] && npm.sites == ["registry.npmjs.org"])
        #expect(npm.testPatterns == ProjectProfile.usualTestPatterns && npm.copiedFiles.isEmpty && !npm.testsOneByOne)
        let pnpm = try guess(["package.json": scripts, "pnpm-lock.yaml": ""])
        #expect([pnpm.setup, pnpm.test, pnpm.run] == ["pnpm install --frozen-lockfile", "pnpm test", "pnpm run dev"])
        let yarn = try guess(["package.json": #"{"scripts":{"start":"node ."}}"#, "yarn.lock": ""])
        #expect([yarn.setup, yarn.test, yarn.run] == ["yarn install --frozen-lockfile", "", "yarn start"])
        #expect(try guess(["package.json": "{}"]).setup == "npm install")

        let tools = try project(["sdk/bin/flutter": "#!/bin/sh"])
        defer { try? FileManager.default.removeItem(at: tools) }
        #expect(chmod(tools.appendingPathComponent("sdk/bin/flutter").path, 0o755) == 0)
        try FileManager.default.createSymbolicLink(at: tools.appendingPathComponent("flutter"),
                                                   withDestinationURL: tools.appendingPathComponent("sdk/bin/flutter"))
        let flutter = try guess(["pubspec.yaml": ""], programs: ["/tidak ada", tools.path])
        #expect([flutter.setup, flutter.test] == ["flutter pub get", "flutter test"] && flutter.run.contains("$PORT"))
        #expect(flutter.sites == ["pub.dev", "storage.googleapis.com"])
        #expect(flutter.toolFolders == [tools.resolvingSymlinksInPath().appendingPathComponent("sdk").path])

        let swift = try guess(["Package.swift": ""])
        #expect([swift.setup, swift.test, swift.run] == ["swift package --disable-sandbox resolve", "swift test --disable-sandbox", ""])
        #expect(swift.sites == ["github.com"])
    }

    @Test func placeholderNpmTestMeansNoTests() throws {
        let root = try project(["package.json": #"{"scripts":{"test":"echo \"Error: no test specified\" && exit 1"}}"#])
        defer { try? FileManager.default.removeItem(at: root) }
        #expect(ProjectProfile.guess(at: root).test.isEmpty)
    }

    @Test func unknownProjectStaysEmpty() throws {
        let root = try project(["catatan.txt": ""])
        defer { try? FileManager.default.removeItem(at: root) }
        #expect(ProjectProfile.guess(at: root) == ProjectProfile())
    }

    @Test func testPatternsMatchNestedFiles() {
        let profile = ProjectProfile()
        for path in ["Tests/A/BTests.swift", "a.test.ts", "src/dalam/a.spec.tsx", "src/__tests__/a.js", "test/a", "pkg/kasir_test.go",
                     "spec/kasir_spec.rb", "test_kasir.py", "packages/x/test/a.js", "src/test/java/A.java"] {
            #expect(profile.isTestFile(path), "\(path)")
        }
        for path in ["src/latest.ts", "src/test.ts", "src/contest/a.ts", "Tests", "a.tests", "src/a_tester.go", ""] {
            #expect(!profile.isTestFile(path), "\(path)")
        }
    }

    @Test func sitesMustBeHostNames() {
        var profile = ProjectProfile()
        for site in ["example.com", "API.Example.com", "example.com"] {
            let allowed = profile.allow(site: site)
            #expect(allowed, "\(site)")
        }
        #expect(profile.sites == ["example.com", "api.example.com"])
        for site in ["https://a.com/x", "*", "*.com", "", "com", "a.com:80", "a..com", ".a.com", "a.com.", "-a.com", "1.2.3.4", "a b.com", "é.com"] {
            let allowed = profile.allow(site: site)
            #expect(!allowed, "\(site)")
        }
        #expect(profile.sites.count == 2)
    }

    @Test func copiedFilesStayInTheProject() throws {
        let base = try project(["proyek/.env": "", "proyek/dalam/a": "", "proyek/.git/config": "", "rahasia": ""])
        defer { try? FileManager.default.removeItem(at: base) }
        let root = base.appendingPathComponent("proyek"), profile = ProjectProfile()
        try FileManager.default.createSymbolicLink(at: root.appendingPathComponent("keluar"), withDestinationURL: base.appendingPathComponent("rahasia"))
        #expect(profile.issue(copying: ".env", in: root) == nil && profile.issue(copying: "dalam/a", in: root) == nil)
        for path in ["../rahasia", "keluar", "/etc/hosts", "", ".", "dalam", "dalam/../.env", ".git/config", ".GIT/config", "tidak ada"] {
            #expect(profile.issue(copying: path, in: root) != nil, "\(path)")
        }
    }
}
