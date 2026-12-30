// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "CreatorFlowAPI",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "CreatorFlowAPI", targets: ["CreatorFlowAPI"])],
    dependencies: [
        .package(url: "https://github.com/vapor/vapor.git", exact: "4.121.4")
    ],
    targets: [
        .executableTarget(
            name: "CreatorFlowAPI",
            dependencies: [.product(name: "Vapor", package: "vapor")]
        ),
        .testTarget(
            name: "CreatorFlowAPITests",
            dependencies: [
                "CreatorFlowAPI",
                .product(name: "VaporTesting", package: "vapor")
            ]
        )
    ]
)
