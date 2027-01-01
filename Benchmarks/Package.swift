// swift-tools-version: 6.2
import PackageDescription

// swift-matter's budgets, on ordo-one/package-benchmark. A separate package, so that users never resolve it.
// Run from this directory: `swift package benchmark`, or `swift package benchmark thresholds check`.
let package = Package(
    name: "Benchmarks",
    platforms: [.macOS(.v15)],
    dependencies: [
        .package(name: "swift-matter", path: ".."),
        .package(url: "https://github.com/ordo-one/package-benchmark.git", from: "1.43.0"),
    ],
    targets: [
        .executableTarget(
            name: "MatterBenchmarks",
            dependencies: [
                .product(name: "Benchmark", package: "package-benchmark"),
                .product(name: "Matter", package: "swift-matter"),
                .product(name: "MatterTestCredentials", package: "swift-matter"),
                .product(name: "MatterTesting", package: "swift-matter"),
            ],
            path: "Benchmarks/MatterBenchmarks",
            plugins: [.plugin(name: "BenchmarkPlugin", package: "package-benchmark")]
        )
    ],
    swiftLanguageModes: [.v6]
)
