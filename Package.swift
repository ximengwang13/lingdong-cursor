// swift-tools-version: 5.10

import PackageDescription

let package = Package(
    name: "MacMouseOptimizer",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "MacMouseOptimizer", targets: ["MacMouseOptimizer"])
    ],
    targets: [
        .executableTarget(name: "MacMouseOptimizer")
    ]
)

