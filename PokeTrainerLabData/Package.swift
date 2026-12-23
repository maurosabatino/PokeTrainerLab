// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "PokeTrainerLabData",
    platforms: [
        .iOS("27.0"),
        .macOS(.v14)
    ],
    products: [
        .library(name: "PokeTrainerLabData", targets: ["PokeTrainerLabData"]),
        .executable(name: "PokeTrainerDataCLI", targets: ["PokeTrainerDataCLI"])
    ],
    dependencies: [
        .package(url: "https://github.com/groue/GRDB.swift", from: "7.0.0"),
        .package(path: "../PokeTrainerLabDomain")
    ],
    targets: [
        .target(
            name: "PokeTrainerLabData",
            dependencies: [
                .product(name: "GRDB", package: "GRDB.swift"),
                .product(name: "PokeTrainerLabDomain", package: "PokeTrainerLabDomain")
            ],
            path: "Sources/PokeTrainerLabData",
            resources: [.process("Resources"), .copy("CatalogSnapshot")]
        ),
        .executableTarget(
            name: "PokeTrainerDataCLI",
            dependencies: [
                "PokeTrainerLabData",
                .product(name: "GRDB", package: "GRDB.swift"),
                .product(name: "PokeTrainerLabDomain", package: "PokeTrainerLabDomain")
            ],
            path: "Sources/PokeTrainerDataCLI"
        ),
        .testTarget(
            name: "PokeTrainerLabDataTests",
            dependencies: [
                "PokeTrainerLabData",
                .product(name: "GRDB", package: "GRDB.swift"),
                .product(name: "PokeTrainerLabDomain", package: "PokeTrainerLabDomain")
            ],
            path: "Tests/PokeTrainerLabDataTests",
            resources: [
                .copy("Fixtures")
            ]
        ),
        .testTarget(
            name: "PokeTrainerDataCLITests",
            dependencies: [
                "PokeTrainerDataCLI",
                "PokeTrainerLabData",
                .product(name: "PokeTrainerLabDomain", package: "PokeTrainerLabDomain")
            ],
            path: "Tests/PokeTrainerDataCLITests"
        )
    ]
)
