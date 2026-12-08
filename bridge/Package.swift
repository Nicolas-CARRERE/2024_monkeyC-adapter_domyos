// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "DomyosBridge",
    platforms: [
        .macOS(.v13),
        .iOS(.v17),
    ],
    products: [
        .library(name: "DomyosProtocol", targets: ["DomyosProtocol"]),
        .library(name: "DomyosBridgeKit", targets: ["DomyosBridgeKit"]),
        .executable(name: "DomyosBridge", targets: ["DomyosBridge"]),
    ],
    targets: [
        .target(name: "DomyosProtocol"),
        .target(
            name: "DomyosBridgeKit",
            dependencies: ["DomyosProtocol"]
        ),
        .executableTarget(
            name: "DomyosBridge",
            dependencies: ["DomyosBridgeKit"]
        ),
        .testTarget(
            name: "DomyosProtocolTests",
            dependencies: ["DomyosProtocol"]
        ),
        .testTarget(
            name: "DomyosBridgeKitTests",
            dependencies: ["DomyosBridgeKit"]
        ),
    ],
    swiftLanguageModes: [.v5]
)
