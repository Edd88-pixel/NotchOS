// swift-tools-version: 6.2
import PackageDescription

let mainActor: [SwiftSetting] = [.defaultIsolation(MainActor.self)]

let package = Package(
    name: "NotchOS",
    platforms: [.macOS(.v15)],
    targets: [
        .target(
            name: "NotchKit",
            swiftSettings: mainActor,
            linkerSettings: [
                .linkedFramework("ScreenCaptureKit"),
                .linkedFramework("QuickLookThumbnailing"),
                .linkedFramework("Quartz"),
                .linkedFramework("CoreAudio"),
                .linkedFramework("IOKit"),
                .linkedFramework("Carbon"),
                .linkedFramework("ServiceManagement"),
                .linkedFramework("IOBluetooth"),
                .linkedFramework("CoreBluetooth"),
            ]
        ),
        .executableTarget(name: "NotchOS", dependencies: ["NotchKit"], swiftSettings: mainActor),
        // Development tool: renders every state of the panel to PNG for design review.
        .executableTarget(name: "NotchSnapshots", dependencies: ["NotchKit"], swiftSettings: mainActor),
        .testTarget(name: "NotchOSTests", dependencies: ["NotchKit"], swiftSettings: mainActor),
    ]
)
