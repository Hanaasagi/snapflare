// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "SnapFlare",
    defaultLocalization: "en",
    platforms: [
        .macOS(.v14),
    ],
    products: [
        .executable(name: "SnapFlare", targets: ["SnapFlareLauncher"]),
        // Exists only so Xcode generates a scheme without an executable. Select the
        // SnapFlareKit scheme to use #Preview; Xcode cannot preview code in an executable
        // target.
        .library(name: "SnapFlareKit", targets: ["SnapFlare"]),
    ],
    targets: [
        // All app code lives in this library target.
        .target(
            name: "SnapFlare",
            path: "Sources/SnapFlare",
            resources: [
                .process("Resources"),
            ]
        ),
        // Only starts the app. Keep it free of views so previews keep working.
        .executableTarget(
            name: "SnapFlareLauncher",
            dependencies: ["SnapFlare"],
            path: "Sources/SnapFlareLauncher"
        ),
        .testTarget(
            name: "SnapFlareTests",
            dependencies: ["SnapFlare"],
            path: "Tests/SnapFlareTests"
        ),
    ]
)
