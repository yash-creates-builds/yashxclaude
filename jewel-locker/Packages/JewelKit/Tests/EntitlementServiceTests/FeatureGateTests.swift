import XCTest
@testable import EntitlementService

final class FeatureGateTests: XCTestCase {
    func testV1EverythingUnlocked() {
        let gate = StaticEntitlementService().gate
        XCTAssertTrue(gate.isPlus)
        XCTAssertTrue(gate.canAddItem(currentCount: 500))
        XCTAssertNil(gate.remainingFreeItems(currentCount: 3))
        XCTAssertTrue(PlusFeature.allCases.allSatisfy(gate.isUnlocked))
    }

    func testFreeTierLimits() {
        let gate = FeatureGate(isPlus: false)
        XCTAssertTrue(gate.canAddItem(currentCount: 14))
        XCTAssertFalse(gate.canAddItem(currentCount: 15))
        XCTAssertEqual(gate.remainingFreeItems(currentCount: 10), 5)
        XCTAssertFalse(gate.canExportProof(exportedSoFar: 3))
    }
}

final class FeatureGateFeatureTests: XCTestCase {
    func testFreeFeaturesAreUnlockedWithoutPlus() {
        let gate = FeatureGate(isPlus: false, freeFeatures: [.iCloudBackup])
        XCTAssertTrue(gate.isUnlocked(.iCloudBackup))
        XCTAssertFalse(gate.isUnlocked(.insuranceReport))
    }
}
