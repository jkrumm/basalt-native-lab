// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "SessionProbe",
    platforms: [.macOS("26.0")],
    targets: [
        .executableTarget(
            name: "SessionProbe",
            swiftSettings: [.swiftLanguageMode(.v5)]
        )
    ]
)
