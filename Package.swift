// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "NovaEmulatorStudio",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "NovaEmulatorStudio", targets: ["NovaEmulatorStudio"])
    ],
    targets: [
        .executableTarget(
            name: "NovaEmulatorStudio",
            path: "Sources/NovaEmulatorStudio"
        )
    ]
)
