import XCTest
import JewelCore
@testable import BillChecker

final class BillCheckerTests: XCTestCase {
    let today = Date(timeIntervalSince1970: 1_764_000_000)

    func fairBill() -> BillFacts {
        BillFacts(itemType: .necklace, purity: .k22, grossWeight: 25.35, stoneWeight: 0.85, netWeight: 24.5,
                  billRatePerGram: 6050, goldValue: 148_225, makingCharges: 17_787,
                  gstAmount: 4980.36, totalAmount: 170_992.36, huid: "AB12CD", billDate: today)
    }

    func testFairBillLooksFair() {
        // Market 22K = 6600 × 0.916 ≈ 6045.6 → bill 6050 is within 3%.
        let report = BillChecker().check(fairBill(), market: MarketReference(rate24k: 6600, date: today))
        XCTAssertEqual(report.verdict, .looksFair)
        XCTAssertEqual(report.askCount, 0)
    }

    func testFlagsHighMakingAndMissingHUID() {
        var facts = fairBill()
        facts.makingCharges = 45_000
        facts.huid = nil
        // Keep GST a correct 3% of the new taxable value so only making + HUID are flagged.
        let taxable = 148_225.0 + 45_000
        facts.gstAmount = taxable * 0.03
        facts.totalAmount = taxable * 1.03
        let report = BillChecker().check(facts, market: nil)
        XCTAssertEqual(report.verdict, .thingsToAsk(count: 2)) // making, HUID
        XCTAssertEqual(report.results.first { $0.kind == .gst }?.status, .fine)
        XCTAssertEqual(report.results.first { $0.kind == .maths }?.status, .fine)
        XCTAssertTrue(report.results.contains { $0.kind == .making && $0.status == .ask })
        XCTAssertTrue(report.results.contains { $0.kind == .huid && $0.status == .ask })
    }

    func testNetWeightMismatch() {
        var facts = fairBill()
        facts.netWeight = 25.0
        let result = BillChecker().checkNetWeight(facts)
        XCTAssertEqual(result.status, .ask)
    }

    func testOldBillSkipsRateComparison() {
        var facts = fairBill()
        facts.billDate = today.addingTimeInterval(-90 * 24 * 3600)
        let result = BillChecker().checkRate(facts, market: MarketReference(rate24k: 9000, date: today))
        XCTAssertEqual(result.status, .notChecked)
    }

    func testRateHigh() {
        var facts = fairBill()
        facts.billRatePerGram = 6600
        let result = BillChecker().checkRate(facts, market: MarketReference(rate24k: 6600, date: today))
        XCTAssertEqual(result.status, .ask)
    }
}
