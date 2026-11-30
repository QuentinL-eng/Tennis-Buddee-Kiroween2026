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
        .library(name: "RacketKit", targets: ["RacketKit"]),
        .library(name: "AgentKit", targets: ["AgentKit", "AgentTools"]),
        .library(name: "AgentKitLlama", targets: ["AgentKitLlama"]),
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
        // App-side racket link, shot assembly, simulated racket, scoring, recording (apple/RacketKit).
        .target(name: "RacketKit", dependencies: ["TBCore", "TBProtocol"], path: "apple/RacketKit/Sources/RacketKit",
                swiftSettings: strict),
        .testTarget(name: "RacketKitTests", dependencies: ["RacketKit"], path: "apple/RacketKit/Tests/RacketKitTests",
                    swiftSettings: strict),
        .executableTarget(name: "tb-replay", dependencies: ["TBCore", "TBProtocol"], path: "replay/swift",
                          swiftSettings: strict),
        // Local coach (Phase 3, .kiro/specs/coach): model runtime, generated tool schemas, number guard.
        // llama.cpp prebuilt xcframework, pinned by release tag and SHA-256 (ADR 0011, ADR 0002).
        .binaryTarget(
            name: "llama",
            url: "https://github.com/ggml-org/llama.cpp/releases/download/b12500/llama-b12500-xcframework.zip",
            checksum: "59588ca2691cfddaf36c058d701c8ab606e60cd54076f7746e1bdba2abacf029"
        ),
        // Generated coach tool schemas (make agent-tools, from agent/tools.yaml).
        .target(name: "AgentTools", path: "agent/generated/swift/AgentTools", swiftSettings: strict),
        .target(name: "AgentKit", dependencies: ["AgentTools"], path: "apple/AgentKit/Sources/AgentKit",
                swiftSettings: strict),
        // The on-device runtime, apart because the llama.cpp release has no iOS-simulator slice: simulator test
        // builds of the app leave it out (apple/App/project.yml, target TennisBuddeeDev).
        .target(name: "AgentKitLlama", dependencies: ["AgentKit", "AgentTools", "llama"],
                path: "apple/AgentKit/Sources/AgentKitLlama", swiftSettings: strict),
        .testTarget(name: "AgentKitTests", dependencies: ["AgentKit"], path: "apple/AgentKit/Tests/AgentKitTests",
                    swiftSettings: strict),
        // Coach eval harness on the Mac with the same GGUF and code as the phone (CO-9, make agent-eval);
        // the questions live in agent/eval/questions.yaml.
        .executableTarget(name: "tb-coach-eval", dependencies: ["AgentKit", "AgentKitLlama"], path: "apple/AgentKit/Sources/CoachEval",
                          swiftSettings: strict),
    ]
)
