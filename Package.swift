// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "DesktopGravity",
    platforms: [.macOS(.v12)],
    targets: [
        .executableTarget(
            name: "DesktopGravity",
            path: "Sources/DesktopGravity"
        )
    ]
)
