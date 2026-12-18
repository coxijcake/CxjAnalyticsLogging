// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "CxjAnalyticsLogging",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [
        .library(name: "CxjAnalyticsLogging", targets: ["CxjAnalyticsLogging"])
    ],
    dependencies: [
        .package(url: "https://github.com/coxijcake/CxjLogging.git", from: "1.0.0")
    ],
    targets: [
        .target(
            name: "CxjAnalyticsLogging",
            dependencies: [.product(name: "CxjLogging", package: "CxjLogging")],
            resources: [.process("PrivacyInfo.xcprivacy")]
        ),
        .testTarget(
            name: "CxjAnalyticsLoggingTests",
            dependencies: ["CxjAnalyticsLogging", .product(name: "CxjLogging", package: "CxjLogging")]
        )
    ]
)
