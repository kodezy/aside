// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "aside",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(
            name: "Aside",
            path: "Sources/Aside"
        ),
    ]
)
