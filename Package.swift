// swift-tools-version: 6.2

import PackageDescription

let package = Package(
    name: "Switcher",
    platforms: [.macOS(.v15)],
    products: [
        .library(name: "SwitcherCore", targets: ["SwitcherCore"]),
        .library(name: "SwitcherInputSources", targets: ["SwitcherInputSources"]),
        .library(name: "SwitcherEventTap", targets: ["SwitcherEventTap"]),
        .library(name: "SwitcherAccessibility", targets: ["SwitcherAccessibility"]),
    ],
    targets: [
        .target(name: "SwitcherCore"),
        .target(name: "SwitcherInputSources", dependencies: ["SwitcherCore"]),
        .target(name: "SwitcherEventTap", dependencies: ["SwitcherCore"]),
        .target(name: "SwitcherAccessibility", dependencies: ["SwitcherCore"]),
        .executableTarget(
            name: "SwitcherApp",
            dependencies: ["SwitcherCore", "SwitcherInputSources", "SwitcherEventTap", "SwitcherAccessibility"]
        ),
        .testTarget(name: "SwitcherCoreTests", dependencies: ["SwitcherCore"]),
        .testTarget(name: "SwitcherInputSourcesTests", dependencies: ["SwitcherInputSources"]),
        .testTarget(name: "SwitcherEventTapTests", dependencies: ["SwitcherEventTap"]),
        .testTarget(name: "SwitcherAccessibilityTests", dependencies: ["SwitcherAccessibility"]),
    ]
)
