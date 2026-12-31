// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "KeyTrial",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "KeyTrial", targets: ["KeyTrail"])],
    targets: [
        .executableTarget(name: "KeyTrail"),
        .testTarget(name: "KeyTrailTests", dependencies: ["KeyTrail"])
    ]
)
