// swift-tools-version: 6.2
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "Musica",
    platforms: [
        .macOS(.v26)
    ],
    products: [
        .library(
            name: "Musica",
            targets: ["Musica"]
        ),
        .library(
            name: "MusicaSeparation",
            targets: ["MusicaSeparation"]
        ),
        .library(
            name: "MusicaPractice",
            targets: ["MusicaPractice"]
        ),
        .executable(
            name: "tuner",
            targets: ["tuner"]
        ),
        .executable(
            name: "musica",
            targets: ["musica"]
        ),
    ],
    dependencies: [
        .package(url: "https://github.com/swift-lco/Capture.git", branch: "master"),
        .package(url: "https://github.com/swift-lco/Terminal.git", branch: "master"),
        .package(url: "https://github.com/swift-lco/Arguments.git", branch: "master"),
        .package(url: "https://github.com/swift-lco/Media.git", branch: "master"),
        .package(url: "https://github.com/swift-lco/Readers.git", branch: "master"),
        .package(url: "https://github.com/swift-lco/Writers.git", branch: "master"),
        .package(url: "https://github.com/swift-lco/IO.git", branch: "master"),
    ],
    targets: [
        .target(
            name: "Musica",
        ),
        .target(
            name: "MusicaPractice",
            dependencies: [
                "Musica",
            ],
        ),
        .target(
            name: "MusicaSeparation",
        ),
        .executableTarget(
            name: "tuner",
            dependencies: [
                "Musica",
                "Capture",
                .product(name: "Terminal", package: "Terminal"),
                .product(name: "Arguments", package: "Arguments"),
                // .product(name: "Methods", package: "Methods"),
            ],
            path: "Sources/TunerCLI",
        ),
        .executableTarget(
            name: "musica",
            dependencies: [
                "Musica",
                "MusicaPractice",
                "MusicaSeparation",
                .product(name: "MediaCore", package: "Media"),
                .product(name: "MediaAV", package: "Media"),
                .product(name: "Arguments", package: "Arguments"),
                .product(name: "Readers", package: "Readers"),
                .product(name: "Writers", package: "Writers"),
                .product(name: "IO", package: "IO"),
            ],
            path: "Sources/MusicaCLI",
        ),
    ]
)

