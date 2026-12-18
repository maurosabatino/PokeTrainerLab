// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "PokeTrainerLabDesignSystem",
    platforms: [
        .iOS(.v17)
    ],
    products: [
        .library(name: "PokeTrainerLabDesignSystem", targets: ["PokeTrainerLabDesignSystem"])
    ],
    dependencies: [],
    targets: [
        .target(
            name: "PokeTrainerLabDesignSystem",
            path: "Sources/PokeTrainerLabDesignSystem"
        ),
        .testTarget(
            name: "PokeTrainerLabDesignSystemTests",
            dependencies: ["PokeTrainerLabDesignSystem"],
            path: "Tests/PokeTrainerLabDesignSystemTests"
        )
    ]
)
