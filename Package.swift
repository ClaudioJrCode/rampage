// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "MenuBarStats",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(name: "MenuBarStats", path: "Sources/MenuBarStats")
    ]
)
