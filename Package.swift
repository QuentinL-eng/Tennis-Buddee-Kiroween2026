// swift-tools-version: 6.2
// Root manifest so Swift targets point straight at core/ and protocol/generated/ with no copied sources
// (principle 1: one implementation; requirement C-12). Apple app packages are added here as phases land.
import PackageDescription

let strict: [SwiftSetting] = [.treatAllWarnings(as: .error)]

let package = Package(
    name: "TennisBuddee",
    platforms: [.macOS(.v15), .iOS(.v18), .watchOS(.v11)],
    products: [
        .library(name: "TBCore", targets: ["TBCore"]),
        .library(name: "TBProtocol", targets: ["TBProtocol"]),
    ],
    targets: [
        // The portable C library itself, compiled from core/src.
        .target(
            name: "CCore",
            path: "core",
            exclude: ["tests", "tools", "bindings", "CMakeLists.txt", "README.md"],
            sources: ["src"],
            publicHeadersPath: "include",
            // -ffp-contract=off: ADR 0006, float results must not depend on the optimisation level.
            cSettings: [.treatAllWarnings(as: .error), .unsafeFlags(["-std=c11", "-ffp-contract=off"])]
        ),
        // Thin Swift wrapper over CCore + the generated CoreConfig view.
        .target(name: "TBCore", dependencies: ["CCore"], path: "core/bindings/swift/TBCore",
                swiftSettings: strict),
        .testTarget(name: "TBCoreTests", dependencies: ["TBCore"], path: "core/bindings/swift/TBCoreTests",
                    swiftSettings: strict),
        // Generated protocol bindings (make protocol).
        .target(name: "TBProtocol", path: "protocol/generated/swift/TBProtocol", swiftSettings: strict),
        // Fixture replay runner (replay/FORMAT.md), compared with the C and Python runners by `make golden`.
        .executableTarget(name: "tb-replay", dependencies: ["TBCore", "TBProtocol"], path: "replay/swift",
                          swiftSettings: strict),
    ]
)
