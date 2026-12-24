// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "LyricBar",
    platforms: [.macOS(.v26)],
    targets: [
        .target(name: "LyricCore"),
        .executableTarget(name: "LyricBar", dependencies: ["LyricCore"]),
        .testTarget(name: "LyricCoreTests", dependencies: ["LyricCore"]),
    ]
)
