// swift-tools-version:5.9
// Package SPM à la racine (exigence de SPM pour la consommation par URL) —
// il coexiste avec le build Gradle des modules Android.
import PackageDescription

let package = Package(
    name: "FlowConsent",
    platforms: [.iOS(.v14), .macOS(.v12)],
    products: [
        .library(name: "FlowConsentCore", targets: ["FlowConsentCore"]),
        .library(name: "FlowConsent", targets: ["FlowConsent"]),
    ],
    targets: [
        .target(name: "FlowConsentCore"),
        .target(name: "FlowConsent", dependencies: ["FlowConsentCore"]),
        .testTarget(
            name: "FlowConsentCoreTests",
            dependencies: ["FlowConsentCore"],
            resources: [.copy("Resources/v1.json")]
        ),
        .testTarget(
            name: "FlowConsentTests",
            dependencies: ["FlowConsent"]
        ),
    ]
)
