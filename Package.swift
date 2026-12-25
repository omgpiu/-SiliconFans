// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "SiliconFans",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "SMCKit"),
        .executableTarget(name: "fanctl", dependencies: ["SMCKit"]),
        .executableTarget(name: "SiliconFans", dependencies: ["SMCKit"]),
    ]
)
