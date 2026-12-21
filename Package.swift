// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "fluid-auto-mic",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "fluid-auto-mic", targets: ["AutoMic"]),
        .executable(name: "FluidAutoMic", targets: ["FluidAutoMic"])
    ],
    targets: [
        .target(name: "Detector"),
        .executableTarget(name: "FluidAutoMic", dependencies: ["Detector"]),
        .executableTarget(name: "AutoMic", dependencies: ["Detector"]),
        .executableTarget(name: "DetectorTests", dependencies: ["Detector"], path: "Tests/DetectorTests")
    ]
)
