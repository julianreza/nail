import AppKit
import SwiftUI

/// Satu layar yang difoto. Tinggi 0 berarti ukur sendiri dari isinya, supaya foto
/// tidak memotong komponen yang ditambahkan kemudian.
@MainActor
struct SnapshotCase {
    let name: String
    let size: CGSize
    let view: AnyView

    init(_ name: String, _ width: CGFloat, _ height: CGFloat = 0, view: AnyView) {
        self.name = name
        size = CGSize(width: width, height: height)
        self.view = view
    }
}

/// Menulis setiap layar menjadi PNG, terang dan gelap, untuk diperiksa tanpa Mac.
@MainActor
enum Snapshots {
    static let cases: [SnapshotCase] = KitPage.allCases.map { page in
        SnapshotCase("kit-\(page.rawValue)", 1440, view: AnyView(
            KitPageView(page: page, showsHeader: true)
                .padding(.horizontal, 48)
                .padding(.vertical, 44)
                .frame(maxWidth: .infinity, alignment: .topLeading)
                .background(Theme.base)
                .foregroundStyle(Theme.text)
        ))
    }

    static func write(to directory: URL, only: String? = nil) throws {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for item in cases where only == nil || item.name.hasPrefix(only!) {
            for (suffix, name) in [("terang", NSAppearance.Name.aqua), ("gelap", .darkAqua)] {
                let url = directory.appendingPathComponent("\(item.name)-\(suffix).png")
                try render(item, appearance: name).write(to: url)
                print(url.lastPathComponent)
            }
        }
    }

    // `ImageRenderer` tidak menggambar kontrol AppKit dan tidak menggambar isi ScrollView,
    // jadi view dimuat di jendela di luar layar.
    private static func render(_ item: SnapshotCase, appearance: NSAppearance.Name) throws -> Data {
        Capture.isOffscreen = true
        defer { Capture.isOffscreen = false }

        let look = NSAppearance(named: appearance)!
        var size = item.size
        let host = NSHostingView(rootView: item.view.frame(width: size.width))
        host.appearance = look
        host.layoutSubtreeIfNeeded()
        if size.height == 0 {
            size.height = max(600, host.fittingSize.height.rounded(.up))
        }
        let frame = CGRect(origin: .zero, size: size)
        host.frame = frame
        let window = NSWindow(contentRect: frame.offsetBy(dx: -20000, dy: 0), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.appearance = look
        window.contentView = host
        window.orderFrontRegardless()
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.8))
        defer { window.close() }
        guard let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { throw CocoaError(.fileWriteUnknown) }
        look.performAsCurrentDrawingAppearance { host.cacheDisplay(in: host.bounds, to: bitmap) }
        guard let png = bitmap.representation(using: .png, properties: [:]) else { throw CocoaError(.fileWriteUnknown) }
        return png
    }
}
