// swift-tools-version:5.7
import PackageDescription

let package = Package(
    name: "OnConsent",
    platforms: [.iOS(.v15), .macOS(.v12)],
    products: [.library(name: "OnConsent", targets: ["OnConsent"])],
    targets: [
        .target(name: "OnConsent"),
        .testTarget(name: "OnConsentTests", dependencies: ["OnConsent"]),
    ]
)
