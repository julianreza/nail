import AppKit
import NailCore
import WebKit

/// Menyiapkan tema desain lama dari salinan pekerjaan yang tersimpan. Claude hanya dipakai kalau Nail tidak bisa.
@MainActor
enum ThemeCheck {
    static func live(job file: URL, output: URL) async -> Int32 {
        var failures = 0
        func check(_ name: String, _ passed: Bool) {
            print("\(passed ? "LULUS" : "GAGAL") \(name)")
            if !passed { failures += 1 }
        }
        guard let data = try? Data(contentsOf: file), let saved = try? JSONDecoder().decode(SavedJob.self, from: data),
              let folder = saved.folder else { print("Pekerjaan tidak terbaca"); return 1 }
        let runner = JobRunner(saved: saved, adapters: AppModel.folderAgents(URL(filePath: folder)), slots: AgentSlots(),
                               operations: FakeOperations())
        let old = saved.designs
        let start = Date()
        if runner.job.designs[Stage.designID]?.allSatisfy(DesignTheme.fits) != true {
            runner.prepareTheme()
            await runner.waitUntilIdle()
            print("\(Int(Date().timeIntervalSince(start))) dtk, status: \(String(describing: runner.job.stageStatus[Stage.designID]))")
        }
        let new = runner.job.designs[Stage.designID] ?? []
        check("semua layar siap diberi tema", !new.isEmpty && new.allSatisfy(DesignTheme.fits))
        check("layarnya tetap sama", new.map(\.id) == old.map(\.id) && new.map(\.name) == old.map(\.name))
        for (before, after) in zip(old, new) {
            check("isi dan susunan \(after.name) tetap", content(before.html) == content(after.html))
        }
        try? FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        try? JSONEncoder().encode(runner.saved).write(to: output.appending(path: "hasil.json"))
        for (index, screen) in new.enumerated() {
            if index < old.count { await photograph(old[index].html, screen.isWide, output.appending(path: "\(index)-lama.png")) }
            for (name, theme) in DesignTheme.presets {
                await photograph(screen.html + "<style>\(theme.css(for: screen))</style>", screen.isWide,
                                 output.appending(path: "\(index)-\(name).png"))
            }
        }
        return failures == 0 ? 0 : 1
    }

    /// Halaman tanpa gaya: yang tersisa hanya elemen dan teksnya.
    private static func content(_ html: String) -> String {
        html.replacingOccurrences(of: "(?s)<style.*?</style>", with: "", options: .regularExpression)
            .replacingOccurrences(of: "\\sstyle=(\"[^\"]*\"|'[^']*')", with: "", options: .regularExpression)
            .replacingOccurrences(of: "\\s+", with: "", options: .regularExpression)
    }

    private static func photograph(_ html: String, _ wide: Bool, _ file: URL) async {
        let config = WKWebViewConfiguration()
        config.defaultWebpagePreferences.allowsContentJavaScript = false
        let view = WKWebView(frame: CGRect(x: 0, y: 0, width: wide ? 1024 : 390, height: 720), configuration: config)
        guard let rules = await DesignWebView.offlineRules() else { return }
        config.userContentController.add(rules)
        view.loadHTMLString(html, baseURL: nil)
        try? await Task.sleep(for: .milliseconds(400))
        guard let image = try? await view.takeSnapshot(configuration: nil), let tiff = image.tiffRepresentation,
              let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) else { return }
        try? png.write(to: file)
    }
}
