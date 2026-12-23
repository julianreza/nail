// swift-tools-version: 6.2
import PackageDescription

var products: [Product] = [.library(name: "NailCore", targets: ["NailCore"])]
var targets: [Target] = [
    .target(name: "NailCore"),
    .testTarget(name: "NailCoreTests", dependencies: ["NailCore"]),
]

// App Mac hanya bisa dibangun di macOS; tes NailCore tetap berjalan di Linux.
#if os(macOS)
products.append(.executable(name: "NailApp", targets: ["NailApp"]))
targets.append(.executableTarget(
    name: "NailApp",
    dependencies: ["NailCore"],
    swiftSettings: [.defaultIsolation(MainActor.self)]
))
#endif

let package = Package(name: "Nail", platforms: [.macOS(.v26)], products: products, targets: targets)
