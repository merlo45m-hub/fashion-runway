// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "AtelierAI",
    platforms: [
        .iOS(.v17),
        .macOS(.v14),
        .visionOS(.v1)
    ],
    products: [
        .library(
            name: "AtelierAI",
            targets: ["AtelierAI"]
        ),
        .library(
            name: "AtelierAIUI",
            targets: ["AtelierAIUI"]
        ),
    ],
    dependencies: [
        .package(url: "https://github.com/RevenueCat/purchases-ios.git", from: "5.0.0"),
        .package(url: "https://github.com/automerge/automerge-swift.git", from: "2.0.0"),
        .package(url: "https://github.com/apple/swift-collections.git", from: "1.0.0"),
    ],
    targets: [
        .target(
            name: "AtelierAI",
            dependencies: [
                .product(name: "RevenueCat", package: "purchases-ios"),
                .product(name: "Automerge", package: "automerge-swift"),
                .product(name: "OrderedCollections", package: "swift-collections"),
                "AtelierAIUI",
            ],
            path: "AtelierAI",
            exclude: [
                "Assets.xcassets",
                "Preview Content",
                "AtelierAI.entitlements",
                "Info.plist",
            ],
            resources: [
                .process("Resources"),
            ]
        ),
        .target(
            name: "AtelierAIUI",
            dependencies: [],
            path: "AtelierAIUI",
            resources: [
                .process("Resources"),
            ]
        ),
        .testTarget(
            name: "AtelierAITests",
            dependencies: ["AtelierAI"],
            path: "AtelierAITests"
        ),
    ]
)