// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "SONORA",
    defaultLocalization: "ru",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "SONORA", targets: ["SonoraApp"]),
        .library(name: "CSonoraDSP", targets: ["CSonoraDSP"])
    ],
    targets: [
        .target(
            name: "CSonoraDSP",
            path: "Sources/CSonoraDSP",
            publicHeadersPath: "include",
            cxxSettings: [
                .unsafeFlags(["-O3", "-std=c++17", "-ffast-math"])
            ],
            linkerSettings: [
                .linkedFramework("Accelerate")
            ]
        ),
        .executableTarget(
            name: "SonoraApp",
            dependencies: ["CSonoraDSP"],
            path: "Sources/SonoraApp",
            exclude: ["Info.plist"],
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ],
            linkerSettings: [
                .linkedFramework("SwiftUI"),
                .linkedFramework("AppKit"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("CoreAudio"),
                .linkedFramework("AudioToolbox"),
                .linkedFramework("Accelerate"),
                .linkedFramework("ServiceManagement")
            ]
        ),
        .executableTarget(
            name: "SonoraDSPVerify",
            dependencies: ["CSonoraDSP"],
            path: "Sources/SonoraDSPVerify",
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ]
        ),
        .testTarget(
            name: "SonoraDSPTests",
            dependencies: ["CSonoraDSP"],
            path: "Tests/SonoraDSPTests",
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ]
        )
    ]
)
