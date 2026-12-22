// swift-tools-version: 6.2
// What the Mac and iPhone targets share: the port, the signposts, the lab's paths, the generated tokens and the core's
// Swift face (make ffi-xcframework has to run first).
import PackageDescription

let package = Package(
    name: "LabKit",
    platforms: [.macOS(.v26), .iOS(.v26)],
    products: [.library(name: "LabKit", targets: ["LabKit"])],
    dependencies: [.package(path: "../../../../core/ffi/swift")],
    targets: [
        .target(name: "LabKit", dependencies: [.product(name: "LabCore", package: "swift")]),
        .testTarget(name: "LabKitTests", dependencies: ["LabKit"]),
    ]
)
