// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "DomyosBridge",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .library(name: "DomyosProtocol", targets: ["DomyosProtocol"]),
        .executable(name: "DomyosBridge", targets: ["DomyosBridge"]),
    ],
    targets: [
        .target(name: "DomyosProtocol"),
        .executableTarget(
            name: "DomyosBridge",
            dependencies: ["DomyosProtocol"]
        ),
        .testTarget(
            name: "DomyosProtocolTests",
            dependencies: ["DomyosProtocol"]
        ),
    ],
    swiftLanguageModes: [.v5]
)
