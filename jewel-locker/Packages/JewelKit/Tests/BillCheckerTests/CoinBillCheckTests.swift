import XCTest
import JewelCore
@testable import BillChecker

final class CoinBillCheckTests: XCTestCase {
    /// The Tanishq 1 g 24K coin bill: rate + 5% making + 3% GST = ₹15,562. Should look fair.
    func testTanishqCoinLooksFair() {
        let facts = BillFacts(itemType: .coin, purity: .k24, grossWeight: 1, stoneWeight: 0, netWeight: 1,
                              billRatePerGram: 14388.97, goldValue: 14388.97, makingCharges: 719.45,
                              gstAmount: 453.26, totalAmount: 15562, huid: nil,
                              billDate: Date(timeIntervalSince1970: 1_793_000_000), publishedRate: 14388.97)
        let report = BillChecker().check(facts, market: nil)
        XCTAssertEqual(report.verdict, .looksFair)
        XCTAssertEqual(report.results.first { $0.kind == .huid }?.detail, .huidNotNeededForCoin)
        XCTAssertEqual(report.results.first { $0.kind == .rate }?.status, .fine)
        XCTAssertEqual(report.results.first { $0.kind == .making }?.status, .fine) // 5% is normal for coins
    }

    func testRateAbovePrintedRateIsAsked() {
        let facts = BillFacts(itemType: .necklace, purity: .k22, netWeight: 10, billRatePerGram: 13900,
                              totalAmount: 160_000, huid: "AB12CD", publishedRate: 13190)
        let result = BillChecker().checkRate(facts, market: nil)
        XCTAssertEqual(result.status, .ask)
    }
}
