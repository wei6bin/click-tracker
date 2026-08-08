// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "ClickTracker",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "ClickTracker",
            path: "Sources/ClickTracker",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .testTarget(
            name: "ClickTrackerTests",
            dependencies: ["ClickTracker"],
            path: "Tests/ClickTrackerTests",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
    ]
)
