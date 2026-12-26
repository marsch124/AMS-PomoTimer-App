// swift-tools-version: 5.9
// The rules of AMS PomoTimer: what a template, a phase and a session are; how a running session counts down;
// the history figures; how two copies of the file become one.
// No screens here, so `swift test --package-path Core` runs anywhere in seconds.
// 🚨 Nothing real ever lives in this repository: every example, test and picture uses invented names, dates and figures.
import PackageDescription

let package = Package(
    name: "PomoCore",
    defaultLocalization: "en",
    platforms: [.macOS(.v14), .iOS(.v17)],
    products: [.library(name: "PomoCore", targets: ["PomoCore"])],
    targets: [
        .target(name: "PomoCore"),
        .testTarget(name: "PomoCoreTests", dependencies: ["PomoCore"]),
    ]
)
