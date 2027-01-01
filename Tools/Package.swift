// swift-tools-version: 6.2
import PackageDescription

// Writes the clusters of `Sources/Matter/Generated`. A separate package, so the library and its users never resolve it.
// Run with `Tools/generate.sh`.
let package = Package(
    name: "Tools",
    platforms: [.macOS(.v13)],
    targets: [
        .target(name: "ClusterGenerator"),
        .executableTarget(name: "generate-clusters", dependencies: ["ClusterGenerator"]),
        .testTarget(name: "ClusterGeneratorTests", dependencies: ["ClusterGenerator"]),
    ],
    swiftLanguageModes: [.v6]
)
