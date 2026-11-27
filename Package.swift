// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Questline",
    platforms: [.macOS(.v14)],
    targets: [
        // All logic lives here and is tested. The app target only draws and wires things up.
        .target(name: "QuestlineCore"),
        .executableTarget(name: "Questline", dependencies: ["QuestlineCore"], resources: [.process("Resources")]),
        .testTarget(name: "QuestlineCoreTests", dependencies: ["QuestlineCore"]),
    ]
)
