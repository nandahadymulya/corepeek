// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "CorePeek",
    platforms: [.macOS(.v26)],
    targets: [
        .executableTarget(name: "CorePeek"),
        .testTarget(name: "CorePeekTests", dependencies: ["CorePeek"]),
    ],
    swiftLanguageModes: [.v5]
)
