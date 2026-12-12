// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Ultrabar",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "BMAP", targets: ["BMAP"]),
        .library(name: "HeadphoneKit", targets: ["HeadphoneKit"]),
        .library(name: "MacAudio", targets: ["MacAudio"]),
        .executable(name: "Ultrabar", targets: ["Ultrabar"]),
        .executable(name: "ultractl", targets: ["ultractl"]),
    ],
    targets: [
        // The wire protocol: packets, framing and typed messages. No Bluetooth.
        .target(name: "BMAP"),
        // The Mac's audio outputs and volume, through CoreAudio.
        .target(name: "MacAudio"),
        // Talking to real headphones over IOBluetooth RFCOMM.
        .target(name: "HeadphoneKit", dependencies: ["BMAP", "MacAudio"]),
        // The menu bar app.
        .executableTarget(name: "Ultrabar", dependencies: ["HeadphoneKit", "MacAudio"]),
        // The command-line tool, for scripts and shortcuts.
        .executableTarget(name: "ultractl", dependencies: ["HeadphoneKit"]),
        .testTarget(name: "BMAPTests", dependencies: ["BMAP"]),
        .testTarget(name: "HeadphoneKitTests", dependencies: ["HeadphoneKit"]),
    ]
)
