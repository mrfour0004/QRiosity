// swift-tools-version: 6.2

import PackageDescription

let package = Package(
    name: "Dew",
    platforms: [
        .iOS(.v26)
    ],
    products: [
        .library(
            name: "Dew",
            targets: ["Dew"]
        )
    ],
    targets: [
        .target(
            name: "Dew"
        ),
        .testTarget(
            name: "DewTests",
            dependencies: ["Dew"]
        )
    ]
)
