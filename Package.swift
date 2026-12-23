// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "BackgroundCountdown",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "BackgroundCountdown", targets: ["BackgroundCountdown"])
    ],
    targets: [
        // Plain Foundation code: the settings file, dates and countdown maths. Unit tested.
        .target(name: "CountdownCore"),
        // The Mac app itself: menu bar icon, clock windows and the editor.
        .executableTarget(name: "BackgroundCountdown", dependencies: ["CountdownCore"]),
        .testTarget(name: "CountdownCoreTests", dependencies: ["CountdownCore"])
    ]
)
