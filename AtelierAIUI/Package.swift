// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "AtelierAIUI",
    platforms: [.iOS(.v17)],
    products: [
        .library(name: "AtelierAIUI", targets: ["AtelierAIUI"]),
    ],
    targets: [
        .target(
            name: "AtelierAIUI",
            path: ".",
            exclude: ["Package.swift"],
            sources: ["Colors", "Components", "Plugins", "Tokens"]
        ),
    ]
)
