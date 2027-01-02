// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "swift-matter",
    platforms: [
        .macOS(.v13),
        .iOS(.v16),
        .tvOS(.v16),
        .watchOS(.v9),
        .visionOS(.v1),
    ],
    products: [
        // The Matter protocol, both as a controller and as a device. No Foundation and no I/O: a transport and a
        // discovery are passed in.
        .library(name: "Matter", targets: ["Matter"]),
        // The clusters that the protocol itself doesn't use, typed. Apart, since they cost time and size.
        .library(name: "MatterClusters", targets: ["MatterClusters"]),
        // UDP and mDNS for `Matter`, on SwiftNIO.
        .library(name: "MatterNIO", targets: ["MatterNIO"]),
        // The Matter SDK's public test attestation certificates, for development only.
        .library(name: "MatterTestCredentials", targets: ["MatterTestCredentials"]),
        // A network, a discovery and a storage in memory, to test an app without a device.
        .library(name: "MatterTesting", targets: ["MatterTesting"]),
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-crypto", "4.0.0"..<"6.0.0"),
        .package(url: "https://github.com/apple/swift-nio", from: "2.106.0"),
        .package(url: "https://github.com/mackoj/swift-spake2plus", .upToNextMinor(from: "0.1.0")),
        .package(url: "https://github.com/mackoj/swift-mdns", .upToNextMinor(from: "0.1.0")),
    ],
    targets: [
        .target(
            name: "Matter",
            dependencies: [
                .product(name: "Crypto", package: "swift-crypto"),
                .product(name: "CryptoExtras", package: "swift-crypto"),
                .product(name: "SPAKE2Plus", package: "swift-spake2plus"),
            ],
            swiftSettings: strictSettings
        ),
        .target(name: "MatterClusters", dependencies: ["Matter"], swiftSettings: strictSettings),
        .target(
            name: "MatterNIO",
            dependencies: [
                "Matter",
                .product(name: "NIOCore", package: "swift-nio"),
                .product(name: "NIOPosix", package: "swift-nio"),
                .product(name: "MDNS", package: "swift-mdns"),
                .product(name: "MDNSNIO", package: "swift-mdns"),
            ],
            swiftSettings: strictSettings
        ),
        .target(name: "MatterTestCredentials", dependencies: ["Matter"], swiftSettings: strictSettings),
        .target(name: "MatterTesting", dependencies: ["Matter"], swiftSettings: strictSettings),
        .testTarget(
            name: "MatterTests",
            dependencies: [
                "Matter", "MatterClusters", "MatterTestCredentials", "MatterTesting",
                .product(name: "Crypto", package: "swift-crypto"),
            ],
            swiftSettings: strictSettings
        ),
        .testTarget(
            name: "MatterNIOTests",
            dependencies: [
                "Matter", "MatterClusters", "MatterNIO", "MatterTestCredentials", "MatterTesting",
                .product(name: "NIOCore", package: "swift-nio"),
                .product(name: "MDNS", package: "swift-mdns"),
            ],
            swiftSettings: strictSettings
        ),
    ],
    swiftLanguageModes: [.v6]
)

var strictSettings: [SwiftSetting] {
    [
        .strictMemorySafety(),
        .enableUpcomingFeature("ExistentialAny"),
        .enableUpcomingFeature("InternalImportsByDefault"),
        .enableUpcomingFeature("MemberImportVisibility"),
        .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
        .enableUpcomingFeature("InferIsolatedConformances"),
        .treatAllWarnings(as: .error),
    ]
}
