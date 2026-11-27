// swift-tools-version: 5.9
// HOLLOW FRONT — Swift Playgrounds app project.
// On iPad/macOS (AppleProductTypes available) this builds the iOS app.
// On Linux it builds only the pure-Swift `HollowCore` library + tests (`swift test`).
import PackageDescription

#if canImport(AppleProductTypes)
import AppleProductTypes

let package = Package(
    name: "HollowFront",
    platforms: [.iOS("18.0")],
    products: [
        .iOSApplication(
            name: "Hollow Front",
            targets: ["AppModule"],
            bundleIdentifier: "com.hobby.hollowfront",
            teamIdentifier: "",
            displayVersion: "0.1",
            bundleVersion: "1",
            appIcon: .placeholder(icon: .target),
            accentColor: .presetColor(.orange),
            supportedDeviceFamilies: [.pad],
            supportedInterfaceOrientations: [.landscapeRight, .landscapeLeft],
            appCategory: .actionGames
        )
    ],
    targets: [
        .target(name: "HollowCore", path: "Sources/HollowCore"),
        .executableTarget(
            name: "AppModule",
            dependencies: ["HollowCore"],
            path: "Sources/App",
            resources: [.process("Resources")],
            swiftSettings: [.enableUpcomingFeature("StrictConcurrency")]
        ),
    ]
)
#else
let package = Package(
    name: "HollowFront",
    products: [.library(name: "HollowCore", targets: ["HollowCore"])],
    targets: [
        .target(name: "HollowCore", path: "Sources/HollowCore",
                swiftSettings: [.enableUpcomingFeature("StrictConcurrency")]),
        .testTarget(name: "HollowCoreTests", dependencies: ["HollowCore"],
                    path: "Tests/HollowCoreTests"),
    ]
)
#endif
