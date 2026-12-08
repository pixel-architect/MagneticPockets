// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "MagneticPockets",
    platforms: [.macOS(.v14)],
    dependencies: [
        // Phase 6: the only third-party dependency (PRD §6).
        .package(url: "https://github.com/sparkle-project/Sparkle", from: "2.6.0"),
    ],
    targets: [
        .executableTarget(
            name: "MagneticPockets",
            dependencies: [
                .product(name: "Sparkle", package: "Sparkle"),
            ],
            path: "Sources/MagneticPockets"
        )
    ]
)
