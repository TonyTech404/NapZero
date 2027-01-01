// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "NapCore",
    platforms: [.iOS(.v26), .watchOS(.v26), .macOS(.v26)],
    products: [
        .library(name: "NapCore", targets: ["NapCore"]),
        .executable(name: "napreplay", targets: ["napreplay"]),
        .executable(name: "napbench", targets: ["napbench"]),
    ],
    targets: [
        .target(name: "NapCore"),
        .executableTarget(name: "napreplay", dependencies: ["NapCore"]),
        .executableTarget(name: "napbench", dependencies: ["NapCore"]),
        .testTarget(name: "NapCoreTests", dependencies: ["NapCore"]),
    ]
)
