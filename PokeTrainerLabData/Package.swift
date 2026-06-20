// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "PokeTrainerLabData",
    platforms: [
        .iOS(.v17),
        .macOS(.v14)
    ],
    products: [
        .library(name: "PokeTrainerLabData", targets: ["PokeTrainerLabData"])
    ],
    dependencies: [
        .package(url: "https://github.com/groue/GRDB.swift", from: "6.0.0"),
        .package(path: "../PokeTrainerLabDomain")
    ],
    targets: [
        .target(
            name: "PokeTrainerLabData",
            dependencies: [
                .product(name: "GRDB", package: "GRDB.swift"),
                .product(name: "PokeTrainerLabDomain", package: "PokeTrainerLabDomain")
            ],
            path: "Sources/PokeTrainerLabData"
        ),
        .testTarget(
            name: "PokeTrainerLabDataTests",
            dependencies: [
                "PokeTrainerLabData",
                .product(name: "PokeTrainerLabDomain", package: "PokeTrainerLabDomain")
            ],
            path: "Tests/PokeTrainerLabDataTests",
            resources: [
                .copy("Fixtures")
            ]
        )
    ]
)
