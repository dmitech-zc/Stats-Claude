// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "ClaudeUsageBar",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(name: "ClaudeUsageBar", path: "Sources/ClaudeUsageBar")
    ]
)
