// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "DomyosBridge",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .library(name: "DomyosProtocol", targets: ["DomyosProtocol"])
    ],
    targets: [
        .target(name: "DomyosProtocol"),
        .testTarget(
            name: "DomyosProtocolTests",
            dependencies: ["DomyosProtocol"]
        )
    ],
    swiftLanguageModes: [.v5]
)
