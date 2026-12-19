// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "CleanOrbit",
    defaultLocalization: "es",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "OrbitDomain", targets: ["OrbitDomain"]),
        .library(name: "OrbitInfrastructure", targets: ["OrbitInfrastructure"]),
        .library(name: "OrbitUI", targets: ["OrbitUI"]),
        .executable(name: "CleanOrbit", targets: ["CleanOrbitApp"])
    ],
    targets: [
        // 1. Pure Domain Layer — Zero UI or concrete OS filesystem coupling
        .target(
            name: "OrbitDomain",
            dependencies: [],
            swiftSettings: [
                .enableExperimentalFeature("StrictConcurrency")
            ]
        ),

        // 2. Data & OS Infrastructure Layer — APFS scanner, SystemPathGuard, Trash, Rules
        .target(
            name: "OrbitInfrastructure",
            dependencies: ["OrbitDomain"],
            swiftSettings: [
                .enableExperimentalFeature("StrictConcurrency")
            ]
        ),

        // 3. Presentation & Design System Layer — SwiftUI views, Orbit visual components & ViewModels
        .target(
            name: "OrbitUI",
            dependencies: ["OrbitDomain"],
            swiftSettings: [
                .enableExperimentalFeature("StrictConcurrency")
            ]
        ),

        // 4. Thin Composition Root — Wires Infrastructure into UI
        .executableTarget(
            name: "CleanOrbitApp",
            dependencies: [
                "OrbitDomain",
                "OrbitInfrastructure",
                "OrbitUI"
            ],
            swiftSettings: [
                .enableExperimentalFeature("StrictConcurrency")
            ]
        ),

        // Unit Tests
        .testTarget(
            name: "OrbitDomainTests",
            dependencies: ["OrbitDomain"]
        ),
        .testTarget(
            name: "OrbitInfrastructureTests",
            dependencies: ["OrbitDomain", "OrbitInfrastructure"]
        ),
        .testTarget(
            name: "OrbitUITests",
            dependencies: ["OrbitDomain", "OrbitUI"]
        )
    ]
)
