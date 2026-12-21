// swift-tools-version:5.9
import PackageDescription

// The generated files (Generated/) come from build.sh core: the XCFramework of the Rust static libraries and the
// library-mode Swift bindings. Nothing under Generated/ is tracked.
let package = Package(
    name: "HelloSwift",
    platforms: [.macOS(.v14)],
    targets: [
        .binaryTarget(name: "hello_coreFFI", path: "Generated/HelloCoreFFI.xcframework"),
        .target(name: "HelloCore", dependencies: ["hello_coreFFI"], path: "Generated/swift"),
        .executableTarget(name: "HelloMac", dependencies: ["HelloCore"], path: "Sources/HelloMac"),
    ]
)
