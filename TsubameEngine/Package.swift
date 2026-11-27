// swift-tools-version: 6.4

import PackageDescription

let package = Package(
    name: "TsubameEngine",
    platforms: [.iOS(.v27), .macOS(.v27)],
    products: [
        .library(name: "TsubameEngine", targets: ["TsubameEngine"]),
    ],
    targets: [
        .target(name: "TsubameEngine"),
    ]
)
