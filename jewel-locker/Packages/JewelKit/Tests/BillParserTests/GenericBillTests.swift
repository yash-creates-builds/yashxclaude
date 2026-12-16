import XCTest
import JewelCore
@testable import BillParser

/// Layouts other than the Tanishq invoice the parser was first written for.
final class GenericBillTests: XCTestCase {
    func testGrossAndNetOnOneLine() throws {
        let bill = BillParser().parse(lines: [
            "Shree Ambica Jewellers",
            "22K Gold Chain",
            "Gross Wt: 25.350 Net Wt: 24.500",
        ])
        XCTAssertEqual(try XCTUnwrap(bill.grossWeight), 25.35, accuracy: 0.0001)
        XCTAssertEqual(try XCTUnwrap(bill.netWeight), 24.5, accuracy: 0.0001)
    }

    static let multiItem = [
        "ABC JEWELLERS",
        "Invoice No: 123 Date: 15/08/2023",
        "Customer: Ramesh Nath",
        "Sl Description Purity Gross Wt Stone Wt Net Wt Rate Making Amount",
        "1 Gold Chain 22K 10.500 0.000 10.500 5,500.00 6,000.00 63,750.00",
        "2 Gold Ring 22K 4.250 0.250 4.000 5,500.00 3,000.00 25,000.00",
        "HUID: AB12CD, XY34ZW",
        "Sub Total 88,750.00",
        "CGST 1.5% 1,331.25",
        "SGST 1.5% 1,331.25",
        "Grand Total 91,412.50",
    ]

    func testMultipleItems() throws {
        let bill = BillParser().parse(lines: Self.multiItem)
        XCTAssertEqual(bill.items.count, 2)
        XCTAssertEqual(bill.items[0].itemType, .chain)
        XCTAssertEqual(bill.items[1].itemType, .ring)
        XCTAssertEqual(bill.items[1].netWeight, 4.0)
        XCTAssertEqual(bill.items[1].stoneWeight, 0.25)
        XCTAssertEqual(bill.items[1].amount, 25_000)
        // Single-item fields mirror the first item; totals are bill-wide.
        XCTAssertEqual(bill.itemType, .chain)
        XCTAssertEqual(bill.netWeight, 10.5)
        XCTAssertEqual(bill.ratePerGram, 5500)
        XCTAssertEqual(bill.ratePerGramSource, .printedOnItem)
        XCTAssertEqual(bill.makingCharges, 6000)
        XCTAssertEqual(bill.goldValue, 57_750)
        XCTAssertEqual(try XCTUnwrap(bill.gstAmount), 2662.5, accuracy: 0.001)
        XCTAssertEqual(bill.totalAmount, 91_412.5)
        XCTAssertEqual(bill.otherItemsAmount, 25_000)
        XCTAssertEqual(bill.huids, ["AB12CD", "XY34ZW"])
        XCTAssertEqual(bill.customerName, "Ramesh Nath")
    }

    func testSurnameIsNotAnItem() {
        // "Nath" is a nose pin, "Bali" an earring, "Har" a necklace — but here they are people.
        let bill = BillParser().parse(lines: [
            "Sona Jewellers",
            "Customer: Ramesh Nath",
            "Billed to: Har Bali",
            "Gold Bangle 22K Net Wt 12.000 g",
            "Total 80,000",
        ])
        XCTAssertEqual(bill.itemType, .bangle)

        let noItem = BillParser().parse(lines: ["Customer Name: Payal Nath", "Total 10,000"])
        XCTAssertNil(noItem.itemType)
    }

    func testDiamondCaratsAreNotKarats() throws {
        let bill = BillParser().parse(lines: [
            "Diamond 0.18 ct",
            "22 KT Gold Ring",
            "Gross Wt 4.100 g",
            "Stone Wt 0.50 ct",
            "Net Wt 4.000 g",
        ])
        XCTAssertEqual(bill.purity, .k22)
        // 0.50 ct = 0.1 g
        XCTAssertEqual(try XCTUnwrap(bill.stoneWeight), 0.1, accuracy: 0.0001)
        XCTAssertEqual(BillParser().parse(lines: ["Diamond 0.18 ct solitaire"]).purity, nil)
        XCTAssertEqual(BillParser().parse(lines: ["18 ct gold"]).purity, nil) // "ct" is carats, never karat
    }

    func testPre2020PerTenGramRateIsDetectedByDate() throws {
        let bill = BillParser().parse(lines: [
            "Ganesh Jewellers",
            "Date: 10/05/2018",
            "22K Gold Chain",
            "Net Wt 10.000 g",
            "Gold Rate 22K 29,450.50",
        ])
        XCTAssertEqual(try XCTUnwrap(bill.ratePerGram), 2945.05, accuracy: 0.001) // decimals kept
        // In 2026 a per-gram 22K rate looks like 12,950.
        let modern = BillParser().parse(lines: ["Date: 10/05/2026", "Gold Rate 22K 12,950.00"])
        XCTAssertEqual(modern.ratePerGram, 12_950)
    }

    func testIGST() throws {
        let bill = BillParser().parse(lines: [
            "Delhi Gold House",
            "22K Gold Bangle Net Wt 10.000 g",
            "Gold Value 60,000.00",
            "Making 6,000.00",
            "IGST 3% 1,980.00",
            "Grand Total 67,980.00",
        ])
        XCTAssertEqual(try XCTUnwrap(bill.gstAmount), 1980, accuracy: 0.001)
        XCTAssertEqual(bill.gstPercent, 3)
    }

    func testDiscountOldGoldExchangeAndRoundOff() {
        let bill = BillParser().parse(lines: [
            "Mehta Jewellers",
            "22K Gold Necklace Net Wt 20.000 g",
            "Gold Value 1,20,000.00",
            "Making Charges 12,000.00",
            "Discount 2,000.00",
            "Hallmarking Charges 45.00",
            "CGST 1.5% 1,950.68",
            "SGST 1.5% 1,950.68",
            "Less: Old Gold Exchange 50,000.00",
            "Round Off (-) 0.36",
            "Net Payable 83,946.00",
        ])
        XCTAssertEqual(bill.discount, 2000)
        XCTAssertEqual(bill.oldGoldExchange, 50_000)
        XCTAssertEqual(bill.hallmarkingCharges, 45)
        XCTAssertEqual(bill.roundOff, -0.36)
        XCTAssertEqual(bill.totalAmount, 83_946)
    }

    func testFixOCRDecimalsLeavesCleanTextAlone() {
        for clean in [
            "Gross Wt: 25.350 Net Wt: 24.500",
            "Total 1,25,000.00 paid 15,562.00",
            "Rate 61,500 10.000",
            "Grand Total 1,70,992.36",
            "Invoice No: SGJ/2024/0187 Date: 12/03/2024",
        ] {
            XCTAssertEqual(BillParser.fixOCRDecimals(clean), clean, clean)
        }
    }

    func testStandaloneNineSixteenIsNotPurity() {
        XCTAssertNil(BillParser().parse(lines: ["Amount 916.00", "Qty 916"]).purity)
        XCTAssertEqual(BillParser().parse(lines: ["BIS Hallmark 916"]).purity, .k22)
    }

    func testRateFallsBackToBoardRateWithProvenance() {
        let bill = BillParser().parse(lines: [
            "Standard Rate of 24 Karat/22 Karat Gold Rs: 14388.97 Rs/13190.00 Rs/",
            "22K Gold Ring",
            "Net Wt 5.000 g",
        ])
        XCTAssertEqual(bill.ratePerGram, 13190)
        XCTAssertEqual(bill.ratePerGramSource, .publishedBoardRate)
    }

    func testFooterDateAndHallmarkChargeIgnored() throws {
        let bill = BillParser().parse(lines: [
            "Ganesh Jewellers",
            "22K Gold Ring Net Wt 5.000 g",
            "Total 40,000",
            "1. Prices valid as per circular dated 01/01/2019",
            "2. Hallmarking Charges is Rs.45.00/- per piece.",
        ])
        XCTAssertNil(bill.billDate)
        XCTAssertNil(bill.hallmarkingCharges)
    }
}
