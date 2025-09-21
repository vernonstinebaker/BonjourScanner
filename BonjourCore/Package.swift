// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "BonjourCore",
    platforms: [
        .iOS(.v16), .macOS(.v13)
    ],
    products: [
        .library(name: "BonjourCore", targets: ["BonjourCore"])
    ],
    targets: [
        .target(
            name: "BonjourCore",
            resources: [.process("oui.csv")]
        ),
        .testTarget(
            name: "BonjourCoreTests",
            dependencies: ["BonjourCore"])
    ]
)
