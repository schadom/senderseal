// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "SenderSealCore",
    platforms: [.macOS(.v13)],
    products: [
        .library(name: "SenderSealCore", targets: ["SenderSealCore"]),
    ],
    targets: [
        .target(name: "SenderSealCore"),
        .testTarget(name: "SenderSealCoreTests", dependencies: ["SenderSealCore"]),
    ]
)
