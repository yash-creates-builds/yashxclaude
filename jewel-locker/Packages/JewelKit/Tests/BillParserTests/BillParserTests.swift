import XCTest
import JewelCore
@testable import BillParser

final class BillParserTests: XCTestCase {
    let sample = """
    SHREE GANESH JEWELLERS
    Main Bazar, Ring Road, Surat
    GSTIN: 24ABCDE1234F1Z5
    TAX INVOICE
    Invoice No: SGJ/2024/0187   Date: 12/03/2024
    22K Gold Necklace  BIS 916  HUID: AB12CD
    Gross Wt  Stone Wt  Net Wt
    25.350  0.850  24.500
    Gold Rate 22K  6,050.00 /gm
    Gold Value  1,48,225.00
    Making Charges 12%  17,787.00
    CGST 1.5%  2,490.18
    SGST 1.5%  2,490.18
    Grand Total  1,70,992.36
    """

    func testReadsTypicalBill() throws {
        let bill = BillParser().parse(text: sample)
        XCTAssertEqual(bill.jewellerName, "Shree Ganesh Jewellers")
        XCTAssertEqual(bill.billNumber, "SGJ/2024/0187")
        XCTAssertEqual(bill.huid, "AB12CD")
        XCTAssertEqual(bill.purity, .k22)
        XCTAssertEqual(bill.itemType, .necklace)
        XCTAssertEqual(bill.grossWeight, 25.35)
        XCTAssertEqual(bill.stoneWeight, 0.85)
        XCTAssertEqual(bill.netWeight, 24.5)
        XCTAssertEqual(bill.ratePerGram, 6050)
        XCTAssertEqual(bill.goldValue, 148_225)
        XCTAssertEqual(bill.makingPercent, 12)
        XCTAssertEqual(bill.makingCharges, 17_787)
        XCTAssertEqual(try XCTUnwrap(bill.gstAmount), 4980.36, accuracy: 0.01)
        XCTAssertEqual(bill.gstPercent, 3)
        XCTAssertEqual(bill.totalAmount, 170_992.36)
        let parts = Calendar(identifier: .gregorian).dateComponents([.day, .month, .year], from: try XCTUnwrap(bill.billDate))
        XCTAssertEqual(parts.day, 12)
        XCTAssertEqual(parts.month, 3)
        XCTAssertEqual(parts.year, 2024)
    }

    func testInlineWeightsAndPerTenGramRate() {
        let bill = BillParser().parse(lines: [
            "Lakshmi Gold Palace",
            "Item: Gold Bangles (pair) 18 KT",
            "Net Wt: 30.120 gm",
            "Rate per 10 gm  61,500",
            "MC @ 450 / gm",
            "Total Amount Rs. 2,00,000",
        ])
        XCTAssertEqual(bill.itemType, .bangle)
        XCTAssertEqual(bill.purity, .k18)
        XCTAssertEqual(bill.netWeight, 30.12)
        XCTAssertEqual(bill.ratePerGram, 6150)
        XCTAssertEqual(bill.makingCharges, (450 * 30.12).rounded())
        XCTAssertEqual(bill.totalAmount, 200_000)
    }

    func testEarringWinsOverRingAndGstinIgnored() {
        let bill = BillParser().parse(lines: ["GSTIN 27AAAAA0000A1Z5", "Jhumka earrings 22k 8.2 g"])
        XCTAssertEqual(bill.itemType, .earrings)
        XCTAssertNil(bill.gstAmount)
        XCTAssertEqual(bill.netWeight, 8.2)
    }

    func testCustomerNameVariants() {
        XCTAssertEqual(BillParser.cleanName(" Mrs. Meena  Shah 9876543210"), "Meena Shah")
        XCTAssertEqual(BillParser().parse(lines: ["Billed to: SMT KOKILA BEN PATEL", "Total 100"]).customerName, "Kokila Ben Patel")
        XCTAssertNil(BillParser.cleanName("Details"))
    }

    func testTextualDate() {
        let date = BillParser.date(in: "dated 5th jan 2023")
        XCTAssertNotNil(date)
    }
}
