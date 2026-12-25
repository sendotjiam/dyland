// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "TinyCrew",
    platforms: [.macOS(.v14)],
    targets: [
        // Pure logic: session discovery, metrics maths. No AppKit.
        .target(name: "TinyCrewCore"),
        // The notch island app.
        .executableTarget(name: "TinyCrew", dependencies: ["TinyCrewCore"]),
        .testTarget(
            name: "TinyCrewCoreTests",
            dependencies: ["TinyCrewCore"],
            resources: [.copy("Fixtures")]
        ),
    ]
)
