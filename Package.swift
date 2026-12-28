// swift-tools-version: 6.2
import PackageDescription

var products: [Product] = [.library(name: "NailCore", targets: ["NailCore"])]
var dependencies: [Package.Dependency] = []
var targets: [Target] = [
    .target(name: "NailCore"),
    // Fixture dibaca lewat #filePath, jadi tidak ikut dibangun.
    .testTarget(name: "NailCoreTests", dependencies: ["NailCore"], exclude: ["Fixtures"]),
]

// App Mac dan penyimpanannya hanya bisa dibangun di macOS; tes NailCore tetap berjalan di Linux.
#if os(macOS)
products.append(.executable(name: "NailApp", targets: ["NailApp"]))
targets.append(.executableTarget(
    name: "NailApp",
    dependencies: ["NailCore", "NailStore", "NailCloud"],
    swiftSettings: [.defaultIsolation(MainActor.self)]
))
dependencies.append(.package(url: "https://github.com/groue/GRDB.swift.git", exact: "7.12.1"))
targets.append(.target(name: "NailStore", dependencies: ["NailCore", .product(name: "GRDB", package: "GRDB.swift")]))
targets.append(.testTarget(name: "NailStoreTests", dependencies: ["NailStore"]))
targets.append(.target(name: "NailCloud", dependencies: ["NailCore", "NailStore"]))
targets.append(.testTarget(name: "NailCloudTests", dependencies: ["NailCloud"]))
#endif

let package = Package(name: "Nail", platforms: [.macOS(.v26)], products: products,
                      dependencies: dependencies, targets: targets)
