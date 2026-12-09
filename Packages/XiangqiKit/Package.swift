// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "XiangqiKit",
    platforms: [
        .iOS(.v18),
        .macOS(.v15)
    ],
    products: [
        .library(name: "XiangqiCore", targets: ["XiangqiCore"]),
        .library(name: "XiangqiEngine", targets: ["XiangqiEngine"]),
        .library(name: "XiangqiLevels", targets: ["XiangqiLevels"]),
        .library(name: "XiangqiCoachKit", targets: ["XiangqiCoachKit"]),
        .executable(name: "xqtool", targets: ["xqtool"])
    ],
    targets: [
        .target(
            name: "XiangqiCore"
        ),
        .target(
            name: "XiangqiEngine",
            dependencies: ["XiangqiCore"],
            resources: [.process("Resources")],
            swiftSettings: [
                .unsafeFlags(["-Ounchecked", "-cross-module-optimization"], .when(configuration: .release))
            ]
        ),
        .target(
            name: "XiangqiLevels",
            dependencies: ["XiangqiCore", "XiangqiEngine"]
        ),
        .target(
            name: "XiangqiCoachKit",
            dependencies: ["XiangqiCore", "XiangqiEngine"]
        ),
        .executableTarget(
            name: "xqtool",
            dependencies: ["XiangqiCore", "XiangqiEngine", "XiangqiLevels", "XiangqiCoachKit"]
        ),
        .testTarget(
            name: "XiangqiKitTests",
            dependencies: ["XiangqiCore", "XiangqiEngine", "XiangqiLevels", "XiangqiCoachKit"]
        )
    ]
)
