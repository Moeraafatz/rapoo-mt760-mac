// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "MT760Companion",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "MT760Core",
            targets: ["MT760Core"]
        ),
        .executable(
            name: "MT760Companion",
            targets: ["MT760Companion"]
        )
    ],
    targets: [
        .target(
            name: "MT760Core",
            dependencies: [],
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("ApplicationServices"),
                .linkedFramework("Carbon"),
                .linkedFramework("CoreGraphics"),
                .linkedFramework("CoreVideo"),
                .linkedFramework("IOKit"),
                .linkedFramework("ServiceManagement"),
                .linkedFramework("UserNotifications")
            ]
        ),
        .executableTarget(
            name: "MT760Companion",
            dependencies: ["MT760Core"],
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI")
            ]
        ),
        .testTarget(
            name: "MT760CoreTests",
            dependencies: ["MT760Core"]
        )
    ]
)
