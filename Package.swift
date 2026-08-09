// swift-tools-version: 5.10

import PackageDescription

let package = Package(
    name: "MacMouseOptimizer",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .library(name: "MacMouseOptimizerCore", targets: ["MacMouseOptimizerCore"]),
        .executable(name: "MacMouseOptimizer", targets: ["MacMouseOptimizer"])
    ],
    targets: [
        .target(name: "MacMouseOptimizerCore"),
        .executableTarget(
            name: "MacMouseOptimizer",
            dependencies: ["MacMouseOptimizerCore"]
        ),
        .testTarget(
            name: "MacMouseOptimizerTests",
            dependencies: ["MacMouseOptimizerCore"]
        )
    ]
)
