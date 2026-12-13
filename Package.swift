// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "NotchPanel",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "NotchPanel", targets: ["NotchPanel"])
    ],
    targets: [
        .executableTarget(
            name: "NotchPanel",
            path: "Sources/NotchPanel",
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ]
        )
    ]
)
