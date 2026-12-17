// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "RAMpage",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(name: "RAMpage", path: "Sources/RAMpage"),
        .testTarget(name: "RAMpageTests", dependencies: ["RAMpage"], path: "Tests/RAMpageTests"),
    ]
)
