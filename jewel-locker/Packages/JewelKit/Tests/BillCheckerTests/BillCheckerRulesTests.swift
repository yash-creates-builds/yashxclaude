import XCTest
import JewelCore
@testable import BillChecker

final class BillCheckerRulesTests: XCTestCase {
    func ist(_ y: Int, _ m: Int, _ d: Int) -> Date { CheckTolerances.istDate(y, m, d).addingTimeInterval(12 * 3600) }

    func testRateCopiedFromBoardIsNotComparedWithItself() {
        // Bill charged 13,900/g (gold value 1,39,000 for 10 g) while the board said 13,190.
        let facts = BillFacts(itemType: .necklace, purity: .k22, netWeight: 10, billRatePerGram: 13190,
                              goldValue: 139_000, publishedRate: 13190, billRateSource: .publishedBoardRate)
        let result = BillChecker().checkRate(facts, market: nil)
        XCTAssertEqual(result.status, .ask)
        if case .rateAbovePublished(let bill, let published, _) = result.detail {
            XCTAssertEqual(bill, 13_900, accuracy: 0.001)
            XCTAssertEqual(published, 13_190)
        } else {
            XCTFail("\(result.detail)")
        }
        // Unknown source but identical → also not self-compared; nothing independent → falls through.
        let onlyBoard = BillFacts(purity: .k22, billRatePerGram: 13190, publishedRate: 13190)
        XCTAssertEqual(BillChecker().checkRate(onlyBoard, market: nil).status, .notChecked)
    }

    func testMarketRateOnlyComparedSameDayAndLeniently() {
        let day = ist(2026, 12, 10)
        let market = MarketReference(rate24k: 14_000, date: day)
        // 22K market = 12,824. 3.5% above is normal retail margin → fine.
        var facts = BillFacts(purity: .k22, billRatePerGram: 12_824 * 1.035, billDate: day)
        XCTAssertEqual(BillChecker().checkRate(facts, market: market).status, .fine)
        facts.billRatePerGram = 12_824 * 1.06
        XCTAssertEqual(BillChecker().checkRate(facts, market: market).status, .ask)
        // A bill from three days earlier can't be judged against today's rate.
        facts.billDate = ist(2026, 12, 7)
        XCTAssertEqual(BillChecker().checkRate(facts, market: market).status, .notChecked)
        facts.billDate = nil
        XCTAssertEqual(BillChecker().checkRate(facts, market: market).status, .notChecked)
    }

    func testHUIDDependsOnDateAndWeight() {
        let checker = BillChecker()
        var facts = BillFacts(itemType: .ring, netWeight: 5, billDate: ist(2019, 3, 1))
        XCTAssertEqual(checker.checkHUID(facts).status, .notChecked)
        XCTAssertEqual(checker.checkHUID(facts).detail, .huidNotRequiredThen(billDate: ist(2019, 3, 1)))
        facts.billDate = ist(2024, 3, 1)
        XCTAssertEqual(checker.checkHUID(facts).detail, .huidMissing)
        facts.netWeight = 1.5
        XCTAssertEqual(checker.checkHUID(facts).detail, .huidNotNeededUnder2g)
        facts.netWeight = 5
        facts.billDate = nil
        XCTAssertEqual(checker.checkHUID(facts).detail, .huidNotCheckedNoDate)
        XCTAssertEqual(checker.checkHUID(facts).status, .notChecked)
    }

    func testGSTBefore2017IsVAT() {
        let checker = BillChecker()
        let old = BillFacts(purity: .k22, netWeight: 10, goldValue: 28_000, makingCharges: 2_000, gstAmount: 300,
                            totalAmount: 30_300, billDate: ist(2015, 10, 1))
        let result = checker.checkGST(old)
        XCTAssertEqual(result.status, .fine)
        if case .taxBeforeGST(let percent) = result.detail { XCTAssertEqual(percent ?? 0, 1, accuracy: 0.01) } else { XCTFail() }

        var noTax = old
        noTax.gstAmount = nil
        noTax.totalAmount = 30_000
        XCTAssertEqual(checker.checkGST(noTax).status, .notChecked)
        noTax.billDate = ist(2024, 1, 1)
        XCTAssertEqual(checker.checkGST(noTax).status, .ask)
        noTax.billDate = nil
        XCTAssertEqual(checker.checkGST(noTax).status, .notChecked)
    }

    func testMathsWithDiscountExchangeAndRoundOff() {
        // 1,20,000 gold + 12,000 making − 2,000 discount + 45 hallmarking = 1,30,045 taxable; GST 3% = 3,901.35;
        // − 50,000 old gold → 83,946.35; round off −0.35 → 83,946.
        let facts = BillFacts(itemType: .necklace, purity: .k22, netWeight: 20, goldValue: 120_000,
                              makingCharges: 12_000, gstAmount: 3901.35, totalAmount: 83_946, huid: "AB12CD",
                              billDate: ist(2026, 1, 1), discount: 2000, oldGoldExchange: 50_000,
                              hallmarkingCharges: 45, roundOff: -0.35)
        let report = BillChecker().check(facts, market: nil)
        XCTAssertEqual(report.results.first { $0.kind == .maths }?.status, .fine)
        XCTAssertEqual(report.results.first { $0.kind == .gst }?.status, .fine)
    }

    func testMultiItemTotalUsesOtherItems() {
        let facts = BillFacts(itemType: .chain, purity: .k22, netWeight: 10.5, billRatePerGram: 5500, goldValue: 57_750,
                              makingCharges: 6000, gstAmount: 2662.5, totalAmount: 91_412.5,
                              billDate: ist(2023, 8, 15), otherItemsAmount: 25_000)
        XCTAssertEqual(BillChecker().checkMaths(facts).status, .fine)
        var without = facts
        without.otherItemsAmount = nil
        XCTAssertEqual(BillChecker().checkMaths(without).status, .ask)
    }

    func testMathsToleranceIsTight() {
        // ₹60 off on a ₹1.7 lakh bill used to pass (max(1%, ₹50)); now max(0.1%, ₹10) = ₹171 → still fine,
        // but ₹500 off is asked.
        var facts = BillFacts(netWeight: 24.5, billRatePerGram: 6050, goldValue: 148_225, makingCharges: 17_787,
                              gstAmount: 4980.36, totalAmount: 170_992.36 + 500)
        XCTAssertEqual(BillChecker().checkMaths(facts).status, .ask)
        facts.totalAmount = 170_992.36 + 1
        XCTAssertEqual(BillChecker().checkMaths(facts).status, .fine)
        // Small bills: ₹15 off a ₹5,000 bill is asked (tolerance ₹10).
        let small = BillFacts(goldValue: 4500, makingCharges: 350, gstAmount: 145.5, totalAmount: 4995.5 + 15)
        XCTAssertEqual(BillChecker().checkMaths(small).status, .ask)
    }

    func testNetMuchLowerThanGrossWithoutStoneWeight() {
        let facts = BillFacts(grossWeight: 12, netWeight: 10)
        XCTAssertEqual(BillChecker().checkNetWeight(facts).detail, .stoneWeightNotShown(gross: 12, net: 10))
        XCTAssertEqual(BillChecker().checkNetWeight(BillFacts(grossWeight: 10.02, netWeight: 10)).status, .fine)
    }
}
