// swift-tools-version: 6.3
import PackageDescription

let package = Package(
    name: "SwiftAudio",
    products: [
        .library(name: "SwiftAudioCore", targets: ["SwiftAudioCore"]),
        .executable(name: "swift-audio", targets: ["SwiftAudioCLI"]),
        .executable(name: "swift-audio-gui", targets: ["SwiftAudioGUI"]),
    ],
    dependencies: [
        .package(url: "https://github.com/makoni/swift-adwaita.git", exact: "2.1.1"),
    ],
    targets: [
        .target(name: "SwiftAudioCore"),
        .executableTarget(name: "SwiftAudioCLI", dependencies: ["SwiftAudioCore"]),
        .executableTarget(
            name: "SwiftAudioGUI",
            dependencies: ["SwiftAudioCore", .product(name: "Adwaita", package: "swift-adwaita")]
        ),
        .testTarget(name: "SwiftAudioCoreTests", dependencies: ["SwiftAudioCore"]),
    ],
    swiftLanguageModes: [.v6]
)
