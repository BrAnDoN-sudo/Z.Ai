// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "LocalAI",
    platforms: [
        .iOS(.v17)
    ],
    products: [
        .library(
            name: "LocalAI",
            targets: ["LocalAI"]
        )
    ],
    targets: [
        .target(
            name: "LocalAI",
            path: "."
        )
    ]
)