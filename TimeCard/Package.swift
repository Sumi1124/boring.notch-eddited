// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "TimeCard",
    platforms: [.macOS(.v13)],
    targets: [
        .target(name: "TimeCardCore"),
        .executableTarget(name: "TimeCard", dependencies: ["TimeCardCore"]),
        .testTarget(name: "TimeCardCoreTests", dependencies: ["TimeCardCore"]),
    ]
)
