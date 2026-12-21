// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "DiagnosticCore",
    platforms: [.iOS(.v16), .macOS(.v13)],
    products: [.library(name: "DiagnosticCore", targets: ["DiagnosticCore"])],
    targets: [
        .target(name: "DiagnosticCore"),
        .testTarget(name: "DiagnosticCoreTests", dependencies: ["DiagnosticCore"])
    ]
)
