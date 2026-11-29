// swift-tools-version: 6.4

import PackageDescription

let ownTargetSettings: [SwiftSetting] = [
    .treatAllWarnings(as: .error),
    .enableUpcomingFeature("NonisolatedNonsendingByDefault")
]

let package = Package(
    name: "vault",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "VaultKit", targets: ["VaultKit"]),
        .executable(name: "vault", targets: ["vault"]),
        .executable(name: "vault-agent", targets: ["vault-agent"])
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-argument-parser.git", "1.5.0" ..< "2.0.0")
    ],
    targets: [
        .target(name: "VaultKit", swiftSettings: ownTargetSettings),
        .target(
            name: "VaultSystem",
            dependencies: ["VaultKit"],
            swiftSettings: ownTargetSettings,
            linkerSettings: [.linkedFramework("DiskArbitration"), .linkedFramework("IOKit")]
        ),
        .target(name: "VaultAgentCore", dependencies: ["VaultKit", "VaultSystem"], swiftSettings: ownTargetSettings),
        .target(
            name: "VaultCLICore",
            dependencies: ["VaultKit", "VaultSystem", .product(name: "ArgumentParser", package: "swift-argument-parser")],
            swiftSettings: ownTargetSettings
        ),
        .executableTarget(name: "vault-agent", dependencies: ["VaultAgentCore"], path: "Sources/vault-agent", swiftSettings: ownTargetSettings),
        .executableTarget(name: "vault", dependencies: ["VaultCLICore"], swiftSettings: ownTargetSettings),
        .target(name: "TestSupport", dependencies: ["VaultKit", "VaultSystem", "VaultAgentCore"], path: "Tests/TestSupport", swiftSettings: ownTargetSettings),
        .testTarget(name: "VaultKitTests", dependencies: ["VaultKit", "TestSupport"], resources: [.copy("Fixtures")], swiftSettings: ownTargetSettings),
        .testTarget(name: "VaultSystemTests", dependencies: ["VaultSystem", "TestSupport"], swiftSettings: ownTargetSettings),
        .testTarget(name: "VaultAgentCoreTests", dependencies: ["VaultAgentCore", "TestSupport"], swiftSettings: ownTargetSettings),
        .testTarget(name: "VaultCLICoreTests", dependencies: ["VaultCLICore", "VaultAgentCore", "TestSupport"], swiftSettings: ownTargetSettings),
        .testTarget(name: "IntegrationTests", dependencies: ["TestSupport"], swiftSettings: ownTargetSettings)
    ]
)
