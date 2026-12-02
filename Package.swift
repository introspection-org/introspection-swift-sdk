// swift-tools-version:6.2
import PackageDescription

// Only the SDK's own CI sets this: Xcode builds a package dependency with -suppress-warnings,
// which conflicts with -warnings-as-errors and fails every app that depends on the SDK.
let strictWarnings: [SwiftSetting] =
    Context.environment["INTROSPECTION_SDK_WARNINGS_AS_ERRORS"] != nil ? [.treatAllWarnings(as: .error)] : []

let swiftSettings: [SwiftSetting] =
    [
        .enableUpcomingFeature("ExistentialAny"),
        .enableUpcomingFeature("MemberImportVisibility"),
        .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
        .enableUpcomingFeature("InferIsolatedConformances"),
    ] + strictWarnings

let package = Package(
    name: "IntrospectionSDK",
    platforms: [.iOS(.v18), .macOS(.v15), .tvOS(.v18), .watchOS(.v11), .visionOS(.v2)],
    products: [
        .library(name: "IntrospectionSDK", targets: ["IntrospectionSDK"]),
        // Empty unless the `Telemetry` trait is enabled; see the trait.
        .library(name: "IntrospectionTelemetry", targets: ["IntrospectionTelemetry"]),
        // Empty unless the `Walk` trait is enabled; see the trait.
        .executable(name: "introspection-walk", targets: ["IntrospectionWalkCommand"]),
    ],
    traits: [
        .trait(
            name: "Configuration",
            description: "Reads the client configuration through swift-configuration (environment variables, files, arguments)."
        ),
        .trait(
            name: "Telemetry",
            description:
                "Builds IntrospectionTelemetry: custom events and gen_ai traces over OTLP/HTTP on the OpenTelemetry Swift SDK. Off, the OpenTelemetry packages are not even resolved."
        ),
        .trait(
            name: "Walk",
            description:
                "Builds the introspection-walk executable: the SDK end-to-end walk (WalkTests) without the test runner, for introspection-cloud's SDK walks."
        ),
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-crypto.git", "3.0.0"..<"6.0.0"),
        .package(url: "https://github.com/apple/swift-log.git", from: "1.6.0"),
        .package(url: "https://github.com/apple/swift-distributed-tracing.git", from: "1.7.0"),
        .package(url: "https://github.com/apple/swift-configuration.git", from: "1.2.0"),
        .package(url: "https://github.com/open-telemetry/opentelemetry-swift-core.git", from: "2.6.0"),
        .package(url: "https://github.com/open-telemetry/opentelemetry-swift.git", from: "2.6.0"),
        // 1.42.0 uses `Unicode.Scalar.utf8` (macOS 10.15+) but declares no platforms, so it fails to
        // build for Apple platforms under SwiftPM. Lift the cap once a fixed release ships.
        .package(url: "https://github.com/apple/swift-protobuf.git", "1.38.1"..<"1.42.0"),
        // Test-only: the walk's inline snapshots. A dependency used only by a test target is never
        // resolved for an app that depends on the SDK.
        .package(url: "https://github.com/pointfreeco/swift-snapshot-testing.git", from: "1.19.0"),
    ],
    targets: [
        .target(
            name: "IntrospectionSDK",
            dependencies: [
                .product(name: "Crypto", package: "swift-crypto"),
                .product(name: "Logging", package: "swift-log"),
                .product(name: "Instrumentation", package: "swift-distributed-tracing"),
                .product(
                    name: "Configuration", package: "swift-configuration",
                    condition: .when(traits: ["Configuration"])),
            ],
            resources: [.copy("PrivacyInfo.xcprivacy")],
            swiftSettings: swiftSettings
        ),
        .target(
            name: "IntrospectionTelemetry",
            dependencies: [
                "IntrospectionSDK",
                .product(name: "Logging", package: "swift-log"),
                .product(name: "OpenTelemetryApi", package: "opentelemetry-swift-core", condition: .when(traits: ["Telemetry"])),
                .product(name: "OpenTelemetrySdk", package: "opentelemetry-swift-core", condition: .when(traits: ["Telemetry"])),
                .product(
                    name: "OpenTelemetryProtocolExporterHTTP", package: "opentelemetry-swift",
                    condition: .when(traits: ["Telemetry"])),
            ],
            swiftSettings: swiftSettings
        ),
        .testTarget(
            name: "IntrospectionSDKTests",
            dependencies: [
                "IntrospectionSDK",
                .target(name: "IntrospectionTelemetry", condition: .when(traits: ["Telemetry"])),
                .product(name: "OpenTelemetryApi", package: "opentelemetry-swift-core", condition: .when(traits: ["Telemetry"])),
                .product(name: "OpenTelemetrySdk", package: "opentelemetry-swift-core", condition: .when(traits: ["Telemetry"])),
                .product(
                    name: "OpenTelemetryProtocolExporterHTTP", package: "opentelemetry-swift",
                    condition: .when(traits: ["Telemetry"])),
                .product(name: "SwiftProtobuf", package: "swift-protobuf", condition: .when(traits: ["Telemetry"])),
                .product(name: "Crypto", package: "swift-crypto"),
                .product(
                    name: "Configuration", package: "swift-configuration",
                    condition: .when(traits: ["Configuration"])),
                .product(name: "InlineSnapshotTesting", package: "swift-snapshot-testing"),
                "IntrospectionWalk",
            ],
            resources: [.copy("Fixtures")],
            swiftSettings: swiftSettings
        ),
        // The walk and its HAR transport, shared by WalkTests and introspection-walk; under Tests, so the
        // coverage floor and the duplicate-code gate stay on the SDK.
        .target(
            name: "IntrospectionWalk",
            dependencies: ["IntrospectionSDK", .product(name: "Crypto", package: "swift-crypto")],
            path: "Tests/IntrospectionWalk",
            swiftSettings: swiftSettings
        ),
        .executableTarget(
            name: "IntrospectionWalkCommand",
            dependencies: [.target(name: "IntrospectionWalk", condition: .when(traits: ["Walk"]))],
            path: "Tests/IntrospectionWalkCommand",
            swiftSettings: swiftSettings
        ),
        .executableTarget(
            name: "RuntimesExample", dependencies: ["IntrospectionSDK"], path: "Examples/Runtimes",
            swiftSettings: swiftSettings),
        .executableTarget(
            name: "FederatedExample", dependencies: ["IntrospectionSDK"], path: "Examples/Federated",
            swiftSettings: swiftSettings),
        // The docs snippets: each `// #region docs:<id>` is the code a docs page shows.
        .executableTarget(
            name: "DocsExamples",
            dependencies: [
                "IntrospectionSDK",
                .target(name: "IntrospectionTelemetry", condition: .when(traits: ["Telemetry"])),
            ],
            path: "Examples/Docs",
            swiftSettings: swiftSettings),
    ]
)
