// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Nook",
    defaultLocalization: "en",
    platforms: [.macOS(.v15)],
    targets: [
        .executableTarget(name: "Nook", path: "Nook", exclude: ["Info.plist"], resources: [.process("Resources")]),
        .testTarget(name: "NookTests", dependencies: ["Nook"], path: "NookTests")
    ],
    swiftLanguageModes: [.v5]
)
