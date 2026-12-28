import XCTest
@testable import JewelCore

final class MoneyAndPurityTests: XCTestCase {
    func testRoundsHalfUpOnDecimalValue() {
        XCTAssertEqual(IndianMoney.full(1.005, paise: true), "₹1.01")
        XCTAssertEqual(IndianMoney.full(2.675, paise: true), "₹2.68")
        XCTAssertEqual(IndianMoney.full(0.5), "₹1")
        XCTAssertEqual(IndianMoney.full(0.004, paise: true), "₹0.00")
        XCTAssertEqual(MoneyRounding.paise(1.005), 1.01)
    }

    func testCompactBoundariesRoundLikeFull() {
        XCTAssertEqual(IndianMoney.compact(99_999.6), "₹1L")
        XCTAssertEqual(IndianMoney.full(99_999.6), "₹1,00,000")
        XCTAssertEqual(IndianMoney.compact(99_999.4), "₹99,999")
        XCTAssertEqual(IndianMoney.compact(9_999_999), "₹1Cr")
        XCTAssertEqual(IndianMoney.compact(125_600), "₹1.26L")
        XCTAssertEqual(IndianMoney.compact(-125_000), "−₹1.25L")
        XCTAssertEqual(IndianMoney.compact(-500), "−₹500")
        XCTAssertEqual(IndianMoney.full(-0.2), "₹0") // no "−₹0"
    }

    func testNoTrapsOnExtremeValues() {
        XCTAssertEqual(IndianMoney.grouped(Int64.min).hasPrefix("−"), true)
        XCTAssertFalse(IndianMoney.full(1e25).isEmpty)
        XCTAssertEqual(IndianMoney.full(.nan), "₹—")
    }

    func testSpoken() {
        XCTAssertEqual(IndianMoney.spoken(125_000), "1.25 lakh rupees")
        XCTAssertEqual(IndianMoney.spoken(24_000_000), "2.4 crore rupees")
        XCTAssertEqual(IndianMoney.spoken(85_000), "85,000 rupees")
        XCTAssertEqual(IndianMoney.spoken(-2500), "minus 2,500 rupees")
    }

    func testNumberParsingEdgeCases() {
        XCTAssertEqual(NumberParsing.double(from: "Rs. 62,000"), 62_000)
        XCTAssertEqual(NumberParsing.double(from: "Rs.62,000"), 62_000)
        XCTAssertEqual(NumberParsing.double(from: "₹62,000/-"), 62_000)
        XCTAssertEqual(NumberParsing.double(from: ".5"), 0.5)
        XCTAssertEqual(NumberParsing.double(from: "−2,500"), -2500)
        XCTAssertNil(NumberParsing.double(from: "1.2.3"))
        XCTAssertEqual(NumberParsing.double(from: "12,5"), 12.5) // decimal comma (never a grouping)
        XCTAssertEqual(NumberParsing.double(from: "12,500"), 12_500)
        XCTAssertEqual(NumberParsing.double(from: "1.234,5", locale: Locale(identifier: "de_DE")), 1234.5)
        XCTAssertEqual(NumberParsing.double(from: "12.5 g, 3 pcs"), 12.5)
    }

    func testPurityFactorsAgainstThe999Rate() {
        XCTAssertEqual(Purity.k24.factor, 1.0)
        XCTAssertEqual(Purity.k24.fineness, 0.999, accuracy: 1e-9)
        XCTAssertEqual(Purity.k22.factor, 0.916, accuracy: 1e-9)
        XCTAssertEqual(Purity.k24_995.factor, 995.0 / 999.0, accuracy: 1e-12)
        XCTAssertEqual(Purity(hallmark: "995"), .k24_995)
        XCTAssertEqual(Purity(hallmark: "958"), .k23)
        XCTAssertEqual(Purity(hallmark: "833"), .k20)
        XCTAssertEqual(Purity(hallmark: "375"), .k9)
        XCTAssertEqual(Purity(karat: 9), .k9)
        // Stored raw values must never change.
        XCTAssertEqual(Purity.k24.rawValue, "24K")
        XCTAssertEqual(Purity.k22.rawValue, "22K")
        XCTAssertEqual(Purity.k18.rawValue, "18K")
        XCTAssertEqual(Purity.k14.rawValue, "14K")
        XCTAssertEqual(Purity.k24_995.label, "24K")
    }
}
