// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "PRVisualizer",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "PRVisualizer", targets: ["PRVisualizer"])
    ],
    targets: [
        .target(name: "PRCore"),
        .executableTarget(name: "PRVisualizer", dependencies: ["PRCore"]),
        .testTarget(name: "PRCoreTests", dependencies: ["PRCore"]),
        .testTarget(name: "PRVisualizerTests", dependencies: ["PRVisualizer", "PRCore"])
    ]
)
