// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "KaishaCore",
    platforms: [.macOS(.v15)],
    products: [
        .library(name: "KaishaCore", targets: ["KaishaCore"])
    ],
    targets: [
        .target(
            name: "KaishaCore",
            path: "Sources/KaishaCore"
        ),
        .testTarget(
            name: "KaishaCoreTests",
            dependencies: ["KaishaCore"],
            path: "Tests/KaishaCoreTests",
            resources: [.copy("Fixtures")]
        ),
    ],
    swiftLanguageModes: [.v6]
)
