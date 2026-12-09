// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "TodoBar",
    defaultLocalization: "en",
    platforms: [
        .macOS(.v14),
    ],
    products: [
        .executable(name: "TodoBar", targets: ["TodoBar"]),
        .library(name: "TodoBarCore", targets: ["TodoBarCore"]),
    ],
    targets: [
        .target(
            name: "TodoBarCore",
            resources: [.process("Resources")],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .executableTarget(
            name: "TodoBar",
            dependencies: ["TodoBarCore"],
            resources: [.process("Resources")],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .testTarget(
            name: "TodoBarCoreTests",
            dependencies: ["TodoBarCore"],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
    ]
)
