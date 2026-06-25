// swift-tools-version: 5.10

import PackageDescription

let package = Package(
    name: "ASEF",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "asef", targets: ["ASEF"])
    ],
    targets: [
        .executableTarget(
            name: "ASEF"
        ),
        .testTarget(
            name: "ASEFTests",
            dependencies: ["ASEF"]
        )
    ]
)
