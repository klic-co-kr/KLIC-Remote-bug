// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Remote-bug",
    platforms: [.macOS(.v13)],
    targets: [
        .target(name: "IMECursorCore", path: "Sources/IMECursorCore"),
        .testTarget(
            name: "IMECursorCoreTests",
            dependencies: ["IMECursorCore"],
            path: "Tests/IMECursorCoreTests"
        ),
        .executableTarget(
            name: "Remote-bug",
            dependencies: ["IMECursorCore"],
            path: "Sources/IMECursor",
            linkerSettings: [
                .linkedFramework("Carbon"),
                .linkedFramework("ServiceManagement"),
                .linkedFramework("ApplicationServices"),
            ]
        ),
    ]
)
