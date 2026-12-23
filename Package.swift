// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Nail",
    platforms: [.macOS(.v15)],
    products: [.library(name: "NailCore", targets: ["NailCore"])],
    targets: [
        .target(name: "NailCore"),
        .testTarget(name: "NailCoreTests", dependencies: ["NailCore"]),
    ]
)
