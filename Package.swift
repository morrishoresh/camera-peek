// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "CameraPeek",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "CameraPeek", path: "Sources/CameraPeek")
    ]
)
