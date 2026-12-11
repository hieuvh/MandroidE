// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "MandroidE",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "MandroidE", targets: ["MandroidE"]),
        .executable(name: "MandroidEProbe", targets: ["MandroidEProbe"]),
        .library(name: "MandroidCore", targets: ["MandroidCore"])
    ],
    targets: [
        .target(name: "CArchive", linkerSettings: [.linkedLibrary("archive")]),
        .target(name: "MandroidCore", dependencies: ["CArchive"]),
        .executableTarget(name: "MandroidE", dependencies: ["MandroidCore"], resources: [.copy("Resources/Frida")]),
        .executableTarget(name: "MandroidEProbe", dependencies: ["MandroidCore"]),
        .testTarget(name: "MandroidCoreTests", dependencies: ["MandroidCore"], resources: [.copy("Fixtures")]),
        .testTarget(name: "MandroidEFeatureTests", dependencies: ["MandroidE"])
    ]
)
