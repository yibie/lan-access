// swift-tools-version: 6.0
import PackageDescription
let package = Package(name: "LANAccess", platforms: [.macOS(.v15)], targets: [
    .target(name:"ProcessRead"), .target(name:"ServiceCore", dependencies:["ProcessRead"]),
    .executableTarget(name:"LANAccess", dependencies:["ServiceCore"]),
    .executableTarget(name:"LANWorker"),
    .executableTarget(name:"LANAgent", dependencies:["ServiceCore"]),
    .testTarget(name:"ServiceCoreTests", dependencies:["ServiceCore"])
])
