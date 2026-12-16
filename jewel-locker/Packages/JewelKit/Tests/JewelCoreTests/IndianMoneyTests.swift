import XCTest
@testable import JewelCore

final class IndianMoneyTests: XCTestCase {
    func testFullUsesIndianGrouping() {
        XCTAssertEqual(IndianMoney.full(125_000), "₹1,25,000")
        XCTAssertEqual(IndianMoney.full(1_234_567), "₹12,34,567")
        XCTAssertEqual(IndianMoney.full(999), "₹999")
        XCTAssertEqual(IndianMoney.full(0), "₹0")
        XCTAssertEqual(IndianMoney.full(-2500), "−₹2,500")
        XCTAssertEqual(IndianMoney.full(1250.5, paise: true), "₹1,250.50")
    }

    func testCompact() {
        XCTAssertEqual(IndianMoney.compact(125_000), "₹1.25L")
        XCTAssertEqual(IndianMoney.compact(120_000), "₹1.2L")
        XCTAssertEqual(IndianMoney.compact(24_000_000), "₹2.4Cr")
        XCTAssertEqual(IndianMoney.compact(85_000), "₹85,000")
    }

    func testWeightAndNumberParsing() {
        XCTAssertEqual(WeightFormat.grams(12.350), "12.35 gms")
        XCTAssertEqual(WeightFormat.grams(10), "10 gms")
        XCTAssertEqual(WeightFormat.grams(1), "1 gm")
        XCTAssertEqual(WeightFormat.threeDecimals(1.05), "1.050")
        XCTAssertEqual(NumberParsing.double(from: "₹ 1,25,000.50"), 125_000.5)
        XCTAssertEqual(NumberParsing.double(from: "१२.५"), 12.5)
        XCTAssertEqual(NumberParsing.double(from: "૧૦"), 10)
        XCTAssertNil(NumberParsing.double(from: "abc"))
    }

    func testPurity() {
        XCTAssertEqual(Purity(hallmark: "916"), .k22)
        XCTAssertEqual(Purity(karat: 18), .k18)
        XCTAssertEqual(Purity.k14.factor, 0.585)
    }
}
