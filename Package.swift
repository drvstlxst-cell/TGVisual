// swift-tools-version: 6.0
// TG VISUAL — Swift Package for the platform-independent layers.
//
// The iOS application itself is built by TGVisual.xcodeproj. This package exists so
// that the domain, storage, visual engine, security and Telegram-mapping layers can
// be compiled and unit-tested on a Mac without booting the simulator.

import Foundation
import PackageDescription

let packageRoot = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
let tdlibReady = FileManager.default.fileExists(
    atPath: packageRoot.appendingPathComponent("Vendor/tdlib/ios-arm64/libtdjson.dylib").path
) || FileManager.default.fileExists(
    atPath: packageRoot.appendingPathComponent("Vendor/tdlib/libtdjson.xcframework").path
)
let telegramSwiftSettings: [SwiftSetting] = tdlibReady
    ? [
        .define("TDLIB_AVAILABLE"),
        // SwiftSetting has no headerSearchPath API on all supported toolchains.
        // These flags are only emitted after the reviewed TDLib XCFramework exists.
        .unsafeFlags([
            "-I", packageRoot.appendingPathComponent("Telegram/CTDLib").path
        ])
      ]
    : []

let package = Package(
    name: "TGVisual",
    defaultLocalization: "en",
    platforms: [
        .iOS(.v16),
        .macOS(.v13)
    ],
    products: [
        .library(name: "TGVisualConfig", targets: ["TGVisualConfig"]),
        .library(name: "TGVisualCore", targets: ["TGVisualCore"]),
        .library(name: "TGVisualSecurity", targets: ["TGVisualSecurity"]),
        .library(name: "TGVisualData", targets: ["TGVisualData"]),
        .library(name: "TGVisualEngine", targets: ["TGVisualEngine"]),
        .library(name: "TGVisualTelegram", targets: ["TGVisualTelegram"])
    ],
    targets: [
        .target(
            name: "TGVisualConfig",
            path: "Config",
            exclude: ["Info.plist", "Base.xcconfig", "TDLib.xcconfig", "Local.xcconfig.example"]
        ),
        .target(
            name: "TGVisualCore",
            dependencies: ["TGVisualConfig"],
            path: "Core"
        ),
        .target(
            name: "TGVisualSecurity",
            dependencies: ["TGVisualCore"],
            path: "Security"
        ),
        .target(
            name: "TGVisualData",
            dependencies: ["TGVisualConfig", "TGVisualCore", "TGVisualSecurity"],
            path: "Data"
        ),
        .target(
            name: "TGVisualEngine",
            dependencies: ["TGVisualConfig", "TGVisualCore", "TGVisualData", "TGVisualSecurity"],
            path: "VisualEngine"
        ),
        .target(
            name: "TGVisualTelegram",
            dependencies: ["TGVisualConfig", "TGVisualCore", "TGVisualData", "TGVisualSecurity"],
            path: "Telegram",
            exclude: ["CTDLib"],
            swiftSettings: telegramSwiftSettings
        ),
        .testTarget(
            name: "TGVisualUnitTests",
            dependencies: [
                "TGVisualConfig", "TGVisualCore", "TGVisualSecurity",
                "TGVisualData", "TGVisualEngine", "TGVisualTelegram"
            ],
            path: "Tests/UnitTests",
            resources: [.copy("Fixtures")]
        ),
        .testTarget(
            name: "TGVisualIntegrationTests",
            dependencies: [
                "TGVisualConfig", "TGVisualCore", "TGVisualSecurity",
                "TGVisualData", "TGVisualEngine", "TGVisualTelegram"
            ],
            path: "Tests/IntegrationTests"
        )
    ]
)
