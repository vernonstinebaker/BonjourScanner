// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "BonjourCore",
    platforms: [
        .iOS(.v17), .macOS(.v14)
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
