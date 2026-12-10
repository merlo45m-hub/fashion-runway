// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "AtelierAI",
    platforms: [
        .iOS(.v17),
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "AtelierAI",
            targets: ["AtelierAI"]
        ),
    ],
    dependencies: [
        .package(url: "https://github.com/supabase/supabase-swift.git", from: "2.0.0"),
    ],
    targets: [
        .target(
            name: "AtelierAI",
            dependencies: [
                .product(name: "Supabase", package: "supabase-swift"),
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
        .testTarget(
            name: "AtelierAITests",
            dependencies: ["AtelierAI"],
            path: "AtelierAITests"
        ),
    ]
)