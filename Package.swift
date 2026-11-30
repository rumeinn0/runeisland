// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "NewRuneIsland",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "NewRuneIsland",
            path: "Sources/NewRuneIsland",
            linkerSettings: [
                .linkedFramework("IOKit"),
                .linkedFramework("CoreAudio"),
                .linkedFramework("AudioToolbox"),
                .linkedFramework("ServiceManagement")
            ]
        )
    ]
)
