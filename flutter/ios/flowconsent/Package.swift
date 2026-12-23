// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "flowconsent",
    platforms: [.iOS("14.0")],
    products: [.library(name: "flowconsent", targets: ["flowconsent"])],
    targets: [.target(name: "flowconsent")]
)
