// swift-tools-version:5.9
// Démo iOS : l'écran SwiftUI d'exemple est packagé en *bibliothèque* pour
// rester compilable en CI macOS (`swift build --package-path demo-ios`) sans
// projet Xcode ni simulateur — un target .pbxproj committé serait invérifiable
// à moindre coût et source de conflits. L'app hôte se crée en deux minutes
// dans Xcode : voir README.md et App/FlowConsentDemoApp.swift (fichier à
// copier, volontairement hors compilation).
import PackageDescription

let package = Package(
    name: "FlowConsentDemo",
    platforms: [.iOS(.v15), .macOS(.v12)],
    products: [
        .library(name: "FlowConsentDemoScreen", targets: ["FlowConsentDemoScreen"]),
    ],
    dependencies: [
        // Le package racine du repo (produit FlowConsentCore) : la démo
        // consomme toujours le cœur de la même révision. `name:` est
        // obligatoire : sans lui, l'identité du package serait le nom du
        // dossier de checkout, qui varie (CI, worktrees).
        .package(name: "FlowConsent", path: ".."),
    ],
    targets: [
        .target(
            name: "FlowConsentDemoScreen",
            dependencies: [.product(name: "FlowConsentCore", package: "FlowConsent")]
        ),
    ]
)
