import AppKit
import SwiftUI

struct SnapshotCase {
    let name: String
    let size: CGSize
    let view: AnyView

    init(_ name: String, _ width: CGFloat, _ height: CGFloat, @ViewBuilder view: () -> some View) {
        self.name = name
        size = CGSize(width: width, height: height)
        self.view = AnyView(view())
    }
}

/// Menulis setiap layar menjadi PNG, terang dan gelap, untuk diperiksa tanpa Mac.
enum Snapshots {
    static var cases: [SnapshotCase] {
        KitPage.allCases.map { page in
            SnapshotCase("kit-\(page.rawValue)", 1440, page.height) { KitPageView(page: page) }
        }
    }

    static func write(to directory: URL) throws {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for item in cases {
            for (suffix, name) in [("terang", NSAppearance.Name.aqua), ("gelap", .darkAqua)] {
                let url = directory.appendingPathComponent("\(item.name)-\(suffix).png")
                try render(item, appearance: name).write(to: url)
                print(url.lastPathComponent)
            }
        }
    }

    // `ImageRenderer` tidak menggambar kontrol AppKit, jadi view dimuat di jendela di luar layar.
    private static func render(_ item: SnapshotCase, appearance: NSAppearance.Name) throws -> Data {
        let frame = CGRect(origin: .zero, size: item.size)
        let host = NSHostingView(rootView: item.view.frame(width: item.size.width, height: item.size.height))
        host.frame = frame
        let window = NSWindow(contentRect: frame.offsetBy(dx: -20000, dy: 0), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: appearance)
        window.contentView = host
        window.orderFrontRegardless()
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.6))
        defer { window.close() }
        guard let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { throw CocoaError(.fileWriteUnknown) }
        host.cacheDisplay(in: host.bounds, to: bitmap)
        guard let png = bitmap.representation(using: .png, properties: [:]) else { throw CocoaError(.fileWriteUnknown) }
        return png
    }
}
