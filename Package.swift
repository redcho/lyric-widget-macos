// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "LyricsWidget",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "LyricsWidget", path: "Sources/LyricsWidget")
    ]
)
