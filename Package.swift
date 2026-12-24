// swift-tools-version: 5.9
import PackageDescription

let mac: BuildSettingCondition = .when(platforms: [.macOS])

let package = Package(
    name: "DivanMode",
    platforms: [
        .macOS(.v13),
    ],
    products: [
        .library(name: "DivanModeCore", targets: ["DivanModeCore"]),
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-log.git", from: "1.5.0"),
    ],
    targets: [
        // Builds on macOS, Linux and Windows; everything system-specific is in Platform/.
        .target(
            name: "DivanModeCore",
            dependencies: [
                .product(name: "Logging", package: "swift-log"),
            ],
            linkerSettings: [
                .linkedFramework("GameController", mac),
                .linkedFramework("CoreGraphics", mac),
                .linkedFramework("ApplicationServices", mac),
                .linkedFramework("AppKit", mac),
                .linkedFramework("IOKit", mac),
            ]
        ),
        .testTarget(
            name: "DivanModeCoreTests",
            dependencies: ["DivanModeCore"]
        ),
    ]
)

// The app itself is SwiftUI and AppKit. A port adds its own app target here.
#if os(macOS)
package.products.append(.executable(name: "DivanModeApp", targets: ["DivanModeApp"]))
package.targets.append(
    .executableTarget(
        name: "DivanModeApp",
        dependencies: ["DivanModeCore"],
        linkerSettings: [.linkedFramework("SwiftUI")]
    )
)
#endif
