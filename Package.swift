// swift-tools-version: 6.4

import PackageDescription

let package = Package(
    name: "Rhythm",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [
        .library(name: "RhythmCore", targets: ["RhythmCore"]),
        .library(name: "RhythmUI", targets: ["RhythmUI"]),
    ],
    dependencies: [
        .package(url: "https://github.com/pointfreeco/sqlite-data", from: "1.13.0"),
        .package(url: "https://github.com/groue/GRDB.swift", from: "7.12.0"),
    ],
    targets: [
        .target(
            name: "RhythmCore",
            dependencies: [
                .product(name: "SQLiteData", package: "sqlite-data"),
                .product(name: "GRDB", package: "GRDB.swift"),
            ],
            resources: [.process("Resources")]
        ),
        .target(name: "RhythmUI", dependencies: ["RhythmCore"]),
        .testTarget(name: "RhythmCoreTests", dependencies: ["RhythmCore"]),
    ]
)
