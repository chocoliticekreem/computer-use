// swift-tools-version:5.9
import Foundation
import PackageDescription

// Embedded into the binary so macOS has Bluetooth/Camera usage strings for this CLI.
let infoPlist = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    .appendingPathComponent("Support/Info.plist").path

let package = Package(
    name: "phoned",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "phoned",
            path: "Sources/phoned",
            swiftSettings: [.unsafeFlags(["-strict-concurrency=minimal"])],
            linkerSettings: [
                .linkedFramework("IOBluetooth"),
                .linkedFramework("CoreBluetooth"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("CoreMediaIO"),
                .linkedFramework("Vision"),
                .linkedFramework("Network"),
                .unsafeFlags([
                    "-Xlinker", "-sectcreate", "-Xlinker", "__TEXT",
                    "-Xlinker", "__info_plist", "-Xlinker", infoPlist,
                ]),
            ]
        )
    ],
    swiftLanguageVersions: [.v5]
)
