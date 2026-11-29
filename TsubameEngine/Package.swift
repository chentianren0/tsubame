// swift-tools-version: 6.4

import PackageDescription

let package = Package(
    name: "TsubameEngine",
    platforms: [.iOS(.v27), .macOS(.v27)],
    products: [
        .library(name: "TsubameEngine", targets: ["TsubameEngine"]),
        .executable(name: "tsubame-cli", targets: ["TsubameCLI"]),
    ],
    targets: [
        .target(name: "TsubameEngine"),
        .executableTarget(name: "TsubameCLI", dependencies: ["TsubameEngine"]),
        .testTarget(name: "TsubameEngineTests", dependencies: ["TsubameEngine"]),
    ]
)
