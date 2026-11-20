// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "SnapFlare",
    defaultLocalization: "en",
    platforms: [
        .macOS(.v14),
    ],
    products: [
        .executable(name: "SnapFlare", targets: ["SnapFlare"]),
    ],
    targets: [
        .executableTarget(
            name: "SnapFlare",
            path: "Sources/SnapFlare",
            resources: [
                .process("Resources"),
            ]
        ),
        .testTarget(
            name: "SnapFlareTests",
            dependencies: ["SnapFlare"],
            path: "Tests/SnapFlareTests"
        ),
    ]
)
