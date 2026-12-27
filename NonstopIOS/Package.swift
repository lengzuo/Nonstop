// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "NonstopIOS",
    defaultLocalization: "en",
    platforms: [
        .iOS(.v17),
        .macOS(.v14),
        .tvOS(.v17),
    ],
    products: [
        // Cross-platform core: models + InnerTube/SponsorBlock services (Foundation only).
        .library(
            name: "NonstopIOSCore",
            targets: ["NonstopIOSCore"]
        ),
        // SwiftUI UI layer (iOS/iPadOS/macOS).
        .library(name: "NonstopIOS", targets: ["NonstopIOS"]),
    ],
    dependencies: [
        .package(
            url: "https://github.com/firebase/firebase-ios-sdk",
            from: "12.0.0"
        ),

    ],
    targets: [
        // MARK: Core – iOS, macOS (Foundation only)
        .target(
            name: "NonstopIOSCore",
            dependencies: [],
            path: "Sources/NonstopIOSCore",
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        // MARK: UI – iOS/iPadOS/macOS (SwiftUI)
        .target(
            name: "NonstopIOS",
            dependencies: [
                "NonstopIOSCore",
                .product(name: "FirebaseCrashlytics", package: "firebase-ios-sdk"),
            ],
            path: "Sources/NonstopIOS",
            resources: [
                .process("Localizable.xcstrings"),
                .copy("Resources/yt.solver.lib.min.js"),
                .copy("Resources/yt.solver.core.min.js"),
            ],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        // MARK: Tests
        .testTarget(
            name: "NonstopIOSTests",
            dependencies: ["NonstopIOSCore", "NonstopIOS"],
            path: "Tests/NonstopIOSTests",
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
    ]
)
