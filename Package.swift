// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "Mobby",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "MobbyCore",
            targets: ["MobbyCore"]
        )
    ],
    targets: [
        .target(
            name: "MobbyCore",
            path: "Sources/MobbyCore"
        ),
        .testTarget(
            name: "MobbyCoreTests",
            dependencies: ["MobbyCore"],
            path: "Tests/MobbyCoreTests"
        )
    ]
)
