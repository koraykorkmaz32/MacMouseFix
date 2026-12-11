// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "MacMouseFix",
    platforms: [
        .macOS(.v13)
    ],
    targets: [
        .executableTarget(
            name: "MacMouseFix",
            path: "Sources"
        )
    ]
)
