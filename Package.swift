// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Dyland",
    platforms: [.macOS(.v14)],
    targets: [
        // Pure logic: session discovery, metrics maths. No AppKit.
        .target(name: "DylandCore"),
        // The notch island app.
        .executableTarget(name: "Dyland", dependencies: ["DylandCore"]),
        .testTarget(
            name: "DylandCoreTests",
            dependencies: ["DylandCore"],
            resources: [.copy("Fixtures")]
        ),
    ]
)
