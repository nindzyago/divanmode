// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "DivanMode",
    platforms: [
        .macOS(.v13),
    ],
    products: [
        .library(name: "DivanModeCore", targets: ["DivanModeCore"]),
        .executable(name: "DivanModeApp", targets: ["DivanModeApp"]),
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-log.git", from: "1.5.0"),
    ],
    targets: [
        .target(
            name: "DivanModeCore",
            dependencies: [
                .product(name: "Logging", package: "swift-log"),
            ],
            linkerSettings: [
                .linkedFramework("GameController"),
                .linkedFramework("CoreGraphics"),
                .linkedFramework("ApplicationServices"),
                .linkedFramework("AppKit"),
            ]
        ),
        .executableTarget(
            name: "DivanModeApp",
            dependencies: [
                "DivanModeCore",
            ],
            linkerSettings: [
                .linkedFramework("SwiftUI"),
            ]
        ),
        .testTarget(
            name: "DivanModeCoreTests",
            dependencies: ["DivanModeCore"]
        ),
    ]
)
