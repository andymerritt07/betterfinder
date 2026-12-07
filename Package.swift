// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "BetterFinder",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "BetterFinder", path: "Sources/BetterFinder")
    ]
)
