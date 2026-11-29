// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "RkbxLinkMac",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "RkbxLinkMac", targets: ["RkbxLinkMac"])
    ],
    targets: [
        .executableTarget(name: "RkbxLinkMac")
    ]
)
