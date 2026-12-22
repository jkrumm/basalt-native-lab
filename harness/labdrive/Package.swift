// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "labdrive",
    platforms: [.macOS(.v14)],
    targets: [
        // Everything that decides something: scenario and arm files, frame analysis, the campaign loop. No I/O beyond reading a file.
        .target(name: "LabdriveCore"),
        // The one private interface: live signposts, behind a header of our own.
        .target(name: "SignpostTap"),
        // The adapters: windows, events, capture, signposts, processes, the sampler.
        .executableTarget(name: "labdrive", dependencies: ["LabdriveCore", "SignpostTap"], swiftSettings: [.swiftLanguageMode(.v5)]),
        // The instrument's own test window.
        .executableTarget(name: "StallWindow", path: "Fixtures/StallWindow", exclude: ["arm.toml"], swiftSettings: [.swiftLanguageMode(.v5)]),
        // The a11y walker's test window (scripts/a11y-fixture.sh wraps it into a bundle).
        .executableTarget(name: "A11yFixture", path: "Fixtures/A11yFixture", exclude: ["arm.toml"], swiftSettings: [.swiftLanguageMode(.v5)]),
        .testTarget(name: "LabdriveCoreTests", dependencies: ["LabdriveCore", "SignpostTap"]),
    ]
)
