// swift-tools-version: 5.10
// JewelKit — the app's separate, testable modules.
// Pure-logic modules (parser, checker, valuation, rates, entitlements) have no UIKit
// dependency and are unit-tested on macOS and Linux. Camera / Vision / PDF / Face ID modules are iOS-only.
import PackageDescription

/// Complete strict-concurrency checking (Swift 6 data-race diagnostics) while staying in the Swift 5 language
/// mode, so the app can adopt Swift 6 mode at its own pace.
let strict: [SwiftSetting] = [.enableExperimentalFeature("StrictConcurrency")]

let package = Package(
    name: "JewelKit",
    defaultLocalization: "en",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "JewelCore", targets: ["JewelCore"]),
        .library(name: "BillParser", targets: ["BillParser"]),
        .library(name: "BillChecker", targets: ["BillChecker"]),
        .library(name: "ValuationEngine", targets: ["ValuationEngine"]),
        .library(name: "GoldRateService", targets: ["GoldRateService"]),
        .library(name: "EntitlementService", targets: ["EntitlementService"]),
        .library(name: "BillScanner", targets: ["BillScanner"]),
        .library(name: "PhotoStudio", targets: ["PhotoStudio"]),
        .library(name: "PDFExporter", targets: ["PDFExporter"]),
        .library(name: "VaultSecurity", targets: ["VaultSecurity"]),
    ],
    targets: [
        .target(name: "JewelCore", swiftSettings: strict),
        .target(name: "BillParser", dependencies: ["JewelCore"], swiftSettings: strict),
        .target(name: "BillChecker", dependencies: ["JewelCore", "ValuationEngine"], swiftSettings: strict),
        .target(name: "ValuationEngine", dependencies: ["JewelCore"], swiftSettings: strict),
        .target(name: "GoldRateService", dependencies: ["JewelCore"], swiftSettings: strict),
        .target(name: "EntitlementService", swiftSettings: strict),
        .target(name: "BillScanner", swiftSettings: strict),
        .target(name: "PhotoStudio", swiftSettings: strict),
        .target(name: "PDFExporter", dependencies: ["JewelCore"], swiftSettings: strict),
        .target(name: "VaultSecurity", swiftSettings: strict),

        .testTarget(name: "JewelCoreTests", dependencies: ["JewelCore"]),
        .testTarget(name: "BillParserTests", dependencies: ["BillParser", "JewelCore"]),
        .testTarget(name: "BillCheckerTests", dependencies: ["BillChecker", "JewelCore"]),
        .testTarget(name: "ValuationEngineTests", dependencies: ["ValuationEngine", "JewelCore"]),
        .testTarget(name: "GoldRateServiceTests", dependencies: ["GoldRateService", "JewelCore"]),
        .testTarget(name: "EntitlementServiceTests", dependencies: ["EntitlementService"]),
        .testTarget(name: "VaultSecurityTests", dependencies: ["VaultSecurity"]),
        .testTarget(name: "BillScannerTests", dependencies: ["BillScanner"]),
    ]
)
