// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "PokeTrainerLabDomain",
    platforms: [
        .iOS("27.0"),
        .macOS(.v14)
    ],
    products: [
        .library(name: "PokeTrainerLabDomain", targets: ["PokeTrainerLabDomain"])
    ],
    dependencies: [],
    targets: [
        .target(
            name: "PokeTrainerLabDomain",
            path: "Sources/PokeTrainerLabDomain",
            resources: [.process("Resources")]
        ),
        .testTarget(
            name: "PokeTrainerLabDomainTests",
            dependencies: ["PokeTrainerLabDomain"],
            path: "Tests/PokeTrainerLabDomainTests"
        )
    ]
)
