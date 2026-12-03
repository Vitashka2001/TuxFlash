// swift-tools-version:5.9
// Development convenience: lets the app and its tests be built with plain
// `swift build` / `swift test` (Command Line Tools, no Xcode). The shipping
// app is built from TuxFlash.xcodeproj (generated from project.yml).
import PackageDescription

let package = Package(
    name: "TuxFlash",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(
            name: "TuxFlash",
            path: "TuxFlash",
            exclude: ["Info.plist", "Assets.xcassets", "Resources"]
        ),
        .testTarget(
            name: "TuxFlashTests",
            dependencies: ["TuxFlash"],
            path: "TuxFlashTests"
        ),
    ]
)
