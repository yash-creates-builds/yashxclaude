import XCTest
import JewelCore
@testable import ValuationEngine

final class ValuationEngineTests: XCTestCase {
    func testValueFormula() {
        // 10 g × 0.916 × ₹7,000 = ₹64,120
        XCTAssertEqual(ValuationEngine.value(netWeight: 10, purity: .k22, rate24k: 7000), 64_120, accuracy: 0.001)
    }

    func testResaleDeduction() {
        XCTAssertEqual(ValuationEngine.resale(value: 100_000, deductionPercent: 8), 92_000, accuracy: 0.001)
        let range = ValuationEngine.resaleRange(value: 100_000, deductionPercent: 8)
        XCTAssertEqual(range.lowerBound, 89_000, accuracy: 0.001)
        XCTAssertEqual(range.upperBound, 95_000, accuracy: 0.001)
    }

    func testSummaryGainOnlyCountsPricedItems() {
        let items = [
            ValuationInput(netWeight: 10, purity: .k22, purchasePrice: 50_000),
            ValuationInput(netWeight: 5, purity: .k18), // inherited, no price
        ]
        let s = ValuationEngine.summarize(items, rate24k: 7000, deductionPercent: 8)
        XCTAssertEqual(s.totalValue, 64_120 + 26_250, accuracy: 0.01)
        XCTAssertEqual(s.purchaseTotal, 50_000)
        XCTAssertEqual(s.gain ?? 0, 14_120, accuracy: 0.01)
        XCTAssertEqual(s.pricedItemCount, 1)
    }

    func testBreakdownSortedBiggestFirst() {
        let entries = ValuationEngine.breakdown([
            (key: "Mom", input: ValuationInput(netWeight: 5, purity: .k22)),
            (key: "Wife", input: ValuationInput(netWeight: 20, purity: .k22)),
            (key: "Mom", input: ValuationInput(netWeight: 5, purity: .k22)),
        ], rate24k: 7000)
        XCTAssertEqual(entries.map(\.key), ["Wife", "Mom"])
        XCTAssertEqual(entries[1].itemCount, 2)
        XCTAssertEqual(entries.map(\.share).reduce(0, +), 1, accuracy: 0.0001)
    }
}
