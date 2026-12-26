// swift-tools-version: 6.2
// Only for `swift test`. build.sh builds the app.
import PackageDescription

let package = Package(
    name: "CorePeek",
    platforms: [.macOS(.v26)],
    targets: [
        .executableTarget(
            name: "CorePeek", path: ".",
            exclude: [
                "Tests", "CorePeek.app", "assets", "Info.plist", "LICENSE", "README.md",
                "CONTRIBUTING.md", "CODE_OF_CONDUCT.md", "build.sh", "install.sh",
            ],
            sources: ["CorePeek.swift"]),
        .testTarget(name: "CorePeekTests", dependencies: ["CorePeek"], path: "Tests", exclude: ["install-test.sh"]),
    ],
    swiftLanguageModes: [.v5]
)
