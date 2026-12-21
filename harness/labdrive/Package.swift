// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "labdrive",
    platforms: [.macOS(.v14)],
    targets: [
        // Everything that decides something: scenario and arm files, frame analysis, the campaign loop. No I/O beyond reading a file.
        .target(name: "LabdriveCore"),
        // The adapters: windows, events, capture, signposts, processes, the sampler.
        .executableTarget(name: "labdrive", dependencies: ["LabdriveCore"], swiftSettings: [.swiftLanguageMode(.v5)]),
        // The instrument's own test window.
        .executableTarget(name: "StallWindow", path: "Fixtures/StallWindow", exclude: ["arm.toml"], swiftSettings: [.swiftLanguageMode(.v5)]),
        .testTarget(name: "LabdriveCoreTests", dependencies: ["LabdriveCore"]),
    ]
)
