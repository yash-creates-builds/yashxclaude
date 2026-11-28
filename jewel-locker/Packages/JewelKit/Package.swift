// swift-tools-version: 5.9
// JewelKit — the app's separate, testable modules.
// Pure-logic modules (parser, checker, valuation, rates, entitlements) have no UIKit
// dependency and can be unit-tested on macOS. Camera / Vision / PDF / Face ID modules are iOS-only.
import PackageDescription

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
        .target(name: "JewelCore"),
        .target(name: "BillParser", dependencies: ["JewelCore"]),
        .target(name: "BillChecker", dependencies: ["JewelCore", "ValuationEngine"]),
        .target(name: "ValuationEngine", dependencies: ["JewelCore"]),
        .target(name: "GoldRateService", dependencies: ["JewelCore"]),
        .target(name: "EntitlementService"),
        .target(name: "BillScanner"),
        .target(name: "PhotoStudio"),
        .target(name: "PDFExporter", dependencies: ["JewelCore"]),
        .target(name: "VaultSecurity"),

        .testTarget(name: "JewelCoreTests", dependencies: ["JewelCore"]),
        .testTarget(name: "BillParserTests", dependencies: ["BillParser", "JewelCore"]),
        .testTarget(name: "BillCheckerTests", dependencies: ["BillChecker", "JewelCore"]),
        .testTarget(name: "ValuationEngineTests", dependencies: ["ValuationEngine", "JewelCore"]),
        .testTarget(name: "GoldRateServiceTests", dependencies: ["GoldRateService", "JewelCore"]),
        .testTarget(name: "EntitlementServiceTests", dependencies: ["EntitlementService"]),
        .testTarget(name: "VaultSecurityTests", dependencies: ["VaultSecurity"]),
    ]
)
