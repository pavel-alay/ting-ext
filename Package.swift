// swift-tools-version: 6.2
import PackageDescription

let v5: [SwiftSetting] = [.swiftLanguageMode(.v5)]

let package = Package(
    name: "TingExt",
    platforms: [.macOS(.v14)],
    dependencies: [.package(path: "Vendor/BobukKit")],
    targets: [
        // Translate: language guess, DeepL coding, dictionary text, learn CSV, settings.
        .target(name: "TranslateCore", dependencies: [.product(name: "BobukCore", package: "BobukKit")], swiftSettings: v5),
        // Calendar: plan, day/week/month/year views, keys, meeting links, settings.
        .target(name: "CalendarCore", dependencies: [.product(name: "BobukCore", package: "BobukKit")], swiftSettings: v5),
        // config.json: the app-wide look and one section per extension.
        .target(name: "AppCore", dependencies: ["TranslateCore", "CalendarCore",
                                                .product(name: "BobukCore", package: "BobukKit")], swiftSettings: v5),
        // The menu bar app: a shell hosting each extension's panel and settings.
        .executableTarget(
            name: "TingExt",
            dependencies: [
                "AppCore",
                "TranslateCore",
                "CalendarCore",
                .product(name: "BobukCore", package: "BobukKit"),
                .product(name: "BobukSystem", package: "BobukKit"),
                .product(name: "BobukUI", package: "BobukKit"),
            ],
            swiftSettings: v5
        ),
        .testTarget(name: "TranslateCoreTests", dependencies: ["TranslateCore"], swiftSettings: v5),
        .testTarget(name: "AppCoreTests", dependencies: ["AppCore", "TranslateCore", "CalendarCore"], swiftSettings: v5),
        .testTarget(name: "CalendarCoreTests", dependencies: ["CalendarCore"], swiftSettings: v5),
    ]
)
