// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "tinker_payments",
    platforms: [.iOS("15.0")],
    products: [
        .library(name: "tinker-payments", targets: ["tinker_payments"])
    ],
    dependencies: [
        .package(name: "FlutterFramework", path: "../FlutterFramework"),
        .package(url: "https://github.com/Tinker-Digital-Ltd/tinker-payments-ios-sdk.git", from: "0.2.0")
    ],
    targets: [
        .target(
            name: "tinker_payments",
            dependencies: [
                .product(name: "FlutterFramework", package: "FlutterFramework"),
                .product(name: "TinkerPayments", package: "tinker-payments-ios-sdk")
            ]
        )
    ]
)
