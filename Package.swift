// swift-tools-version:6.0
import PackageDescription

let v5: [SwiftSetting] = [.swiftLanguageMode(.v5)]

let package = Package(
    name: "Brio",
    platforms: [.macOS(.v15)],
    targets: [
        .target(name: "BrioCore", path: "Sources/BrioCore", swiftSettings: v5),
        .executableTarget(
            name: "Brio",
            dependencies: ["BrioCore"],
            path: "Sources/Brio",
            swiftSettings: v5,
            linkerSettings: [.linkedFramework("Carbon"), .linkedFramework("Metal"), .linkedFramework("IOKit"),
                             .linkedFramework("ServiceManagement")]
        ),
        .testTarget(name: "BrioCoreTests", dependencies: ["BrioCore"], path: "Tests/BrioCoreTests", swiftSettings: v5),
    ]
)
