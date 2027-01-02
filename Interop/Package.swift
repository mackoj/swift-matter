// swift-tools-version: 6.2
import PackageDescription

// Two programs that `run.sh` puts face to face with the Matter SDK's own, and a small one for `Benchmarks/size.sh`.
let package = Package(
    name: "Interop",
    platforms: [.macOS(.v13)],
    dependencies: [.package(name: "swift-matter", path: "..")],
    targets: [
        .executableTarget(name: "interop-device", dependencies: matter),
        .executableTarget(name: "interop-controller", dependencies: matter),
        .executableTarget(
            name: "small-controller", dependencies: products("Matter", "MatterNIO", "MatterTestCredentials")),
    ],
    swiftLanguageModes: [.v6]
)

var matter: [Target.Dependency] { products("Matter", "MatterClusters", "MatterNIO", "MatterTestCredentials") }

func products(_ names: String...) -> [Target.Dependency] {
    names.map { .product(name: $0, package: "swift-matter") }
}
