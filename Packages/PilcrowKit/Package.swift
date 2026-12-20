// swift-tools-version: 6.2

import PackageDescription

// Layers, from the bottom up. A target may import its own layer's declared
// dependencies or anything below, never anything above:
//
//   Feature  ->  UI  ->  Core
//
// Core targets never import SwiftUI or AppKit (enforced by SwiftLint), so they
// build and test fast and can't block the main thread by accident.

/// Settings shared by every target: Swift 6 language mode, warnings as errors.
let strictSettings: [SwiftSetting] = [
    .treatAllWarnings(as: .error),
    .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
    .enableUpcomingFeature("InferIsolatedConformances"),
    .enableUpcomingFeature("MemberImportVisibility"),
]

/// UI and feature targets run on the main actor by default, like the app target.
let mainActorSettings = strictSettings + [.defaultIsolation(MainActor.self)]

let package = Package(
    name: "PilcrowKit",
    platforms: [.macOS(.v26)],
    products: [
        .library(name: "DiffFeature", targets: ["DiffFeature"]),
        .library(name: "ReviewFeature", targets: ["ReviewFeature"]),
        .library(name: "OnboardingFeature", targets: ["OnboardingFeature"]),
        .library(name: "SettingsFeature", targets: ["SettingsFeature"]),
        .library(name: "GitKit", targets: ["GitKit"]),
        .library(name: "AgentKit", targets: ["AgentKit"]),
        .library(name: "Persistence", targets: ["Persistence"]),
    ],
    dependencies: [
        // Syntax highlighting: the tree-sitter runtime and one parser per language. See ADR 0008.
        .package(url: "https://github.com/tree-sitter/swift-tree-sitter", from: "0.9.0"),
        .package(
            url: "https://github.com/alex-pinkus/tree-sitter-swift",
            revision: "82bb3a533e0801fd2bbaa11dc49676e10bf41948"),
        .package(url: "https://github.com/tree-sitter/tree-sitter-javascript", exact: "0.23.1"),
        .package(url: "https://github.com/tree-sitter/tree-sitter-typescript", from: "0.23.2"),
        .package(url: "https://github.com/tree-sitter/tree-sitter-python", exact: "0.23.6"),
        .package(url: "https://github.com/tree-sitter/tree-sitter-go", from: "0.25.0"),
        .package(url: "https://github.com/tree-sitter/tree-sitter-rust", from: "0.24.0"),
        .package(url: "https://github.com/tree-sitter/tree-sitter-json", from: "0.24.0"),
        .package(url: "https://github.com/tree-sitter/tree-sitter-c", from: "0.24.0"),
        .package(url: "https://github.com/tree-sitter/tree-sitter-css", exact: "0.23.2"),
        .package(url: "https://github.com/tree-sitter-grammars/tree-sitter-yaml", exact: "0.7.0"),
        .package(url: "https://github.com/tree-sitter/tree-sitter-bash", from: "0.25.0"),
    ],
    targets: [
        // MARK: Core: Foundation only

        .target(name: "DiffModel", swiftSettings: strictSettings),
        .target(name: "GitKit", dependencies: ["DiffModel"], swiftSettings: strictSettings),
        .target(
            name: "Highlighting",
            dependencies: [
                "DiffModel",
                .product(name: "SwiftTreeSitter", package: "swift-tree-sitter"),
                .product(name: "TreeSitterSwift", package: "tree-sitter-swift"),
                .product(name: "TreeSitterJavaScript", package: "tree-sitter-javascript"),
                .product(name: "TreeSitterTypeScript", package: "tree-sitter-typescript"),
                .product(name: "TreeSitterPython", package: "tree-sitter-python"),
                .product(name: "TreeSitterGo", package: "tree-sitter-go"),
                .product(name: "TreeSitterRust", package: "tree-sitter-rust"),
                .product(name: "TreeSitterJSON", package: "tree-sitter-json"),
                .product(name: "TreeSitterC", package: "tree-sitter-c"),
                .product(name: "TreeSitterCSS", package: "tree-sitter-css"),
                .product(name: "TreeSitterYAML", package: "tree-sitter-yaml"),
                .product(name: "TreeSitterBash", package: "tree-sitter-bash"),
            ],
            exclude: ["Queries/LICENSES.md"],
            resources: [.copy("Queries")],
            swiftSettings: strictSettings
        ),
        .target(name: "AgentKit", swiftSettings: strictSettings),
        .target(
            name: "ChangeBrief",
            dependencies: ["DiffModel", "GitKit", "AgentKit"],
            swiftSettings: strictSettings
        ),
        .target(name: "Persistence", dependencies: ["DiffModel"], swiftSettings: strictSettings),

        // MARK: UI

        .target(name: "DesignSystem", swiftSettings: mainActorSettings),
        .target(
            name: "DiffTextView",
            dependencies: ["DiffModel", "Highlighting", "DesignSystem"],
            swiftSettings: mainActorSettings
        ),

        // MARK: Features

        .target(
            name: "DiffFeature",
            dependencies: [
                "DiffModel", "GitKit", "AgentKit", "Highlighting", "DesignSystem", "DiffTextView", "ReviewFeature",
            ],
            swiftSettings: mainActorSettings
        ),
        .target(
            name: "ReviewFeature",
            dependencies: [
                "DiffModel", "GitKit", "AgentKit", "Highlighting", "Persistence", "DesignSystem", "DiffTextView",
            ],
            swiftSettings: mainActorSettings
        ),
        .target(
            name: "OnboardingFeature",
            dependencies: ["AgentKit", "Persistence", "DesignSystem"],
            swiftSettings: mainActorSettings
        ),
        .target(
            name: "SettingsFeature",
            dependencies: ["AgentKit", "Persistence", "DesignSystem"],
            swiftSettings: mainActorSettings
        ),

        // MARK: Tests

        .testTarget(name: "DiffModelTests", dependencies: ["DiffModel"], swiftSettings: strictSettings),
        .testTarget(name: "GitKitTests", dependencies: ["GitKit", "DiffModel"], swiftSettings: strictSettings),
        .testTarget(name: "AgentKitTests", dependencies: ["AgentKit"], swiftSettings: strictSettings),
        .testTarget(
            name: "HighlightingTests",
            dependencies: ["Highlighting", "DiffModel"],
            swiftSettings: strictSettings
        ),
        .testTarget(
            name: "DiffTextViewTests",
            dependencies: ["DiffTextView", "DiffModel"],
            swiftSettings: strictSettings
        ),
        .testTarget(
            name: "DiffFeatureTests",
            dependencies: ["DiffFeature", "DiffModel", "GitKit"],
            swiftSettings: strictSettings
        ),
        .testTarget(
            name: "ReviewFeatureTests",
            dependencies: ["ReviewFeature", "AgentKit", "DiffModel", "DiffTextView", "GitKit", "Highlighting"],
            swiftSettings: strictSettings
        ),
    ]
)
