import AppKit
import SwiftUI

@main
enum Main {
    static func main() {
        let arguments = CommandLine.arguments
        if let flag = arguments.firstIndex(of: "--snapshot"), arguments.indices.contains(flag + 1) {
            do {
                try Snapshots.write(to: URL(fileURLWithPath: arguments[flag + 1]))
                exit(0)
            } catch {
                FileHandle.standardError.write(Data("Foto layar gagal: \(error)\n".utf8))
                exit(1)
            }
        }
        NailApp.main()
    }
}

struct NailApp: App {
    var body: some Scene {
        Window("Nail", id: "utama") {
            KitGallery().frame(minWidth: 1000, minHeight: 640)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1440, height: 900)
    }
}
