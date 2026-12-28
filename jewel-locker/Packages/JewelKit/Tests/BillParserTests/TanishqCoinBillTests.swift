import XCTest
import JewelCore
@testable import BillParser

/// Real-world layout: Tanishq tax invoice for a 1 g 24K gold coin (6 Nov 2026).
/// Lines are what on-device text recognition returns after joining boxes on the same row.
/// The customer's real name and phone are replaced with a made-up name; phone numbers are never read into fields.
final class TanishqCoinBillTests: XCTestCase {
    static let lines = [
        "TANISHQ",
        "CUSTOMER COPY",
        "TAX INVOICE  DOC/I/MAB/998 Date : 06/11/2026 5:27 pm",
        "TITAN COMPANY LTD  CUSTOMER DETAILS:",
        "Asha patel",
        "03, Shilp Satved, Near Sindhubhavan Community Hall,Sindhu Bhavan Marg,",
        "GSTIN : 24AAACT5131A1Z3",
        "Standard Rate of 24 Karat/22 Karat/18 Karat/14 Karat Gold Rs: 14388.97 Rs/13190.00 Rs/10791.79 Rs/8393.59 Rs/ Standard Rate of 95.00% Purity Platinum Rs: 6,055.00",
        "Variant no/  Purity  Net  Gross  Net Stone  Net Metal  Gross  Making Charges (Rs.)  Scheme*  SGST  CGST  Product",
        "Product description  HSN  Qty  Product Weight  Weight  Weight  Product Price  Discount  (1.50%)  (1.50%)  Value",
        "602821ZWPAAW00  G*- 24Karat  1N  1.000  0.000  1.000  15108.42  719.45  0.00  226.63  226.63  15561.68",
        "COINS 1000  71141910  0.000",
        "Total  1N  1.000  0.000  1.000  15108.42  719.45  0.00  226.63  226.63  15561.68",
        "Total Qty Purchased  1N  Product Total Value  15561.68",
        "CC  15,562.00  Total Other charges value  0.00",
        "Total Amount Paid  15,562.00  Net invoice values  15,562.00",
        "Total Amount to be paid  15,562.00",
        "1. Please note that, the net amount includes Metal Value, Cost of Stones (Precious, Non Precious and other material Charges). Product Making Charges/Wastage Charges, GST and other taxes (as applicable) Upon",
        "8. Hallmarking Charges is Rs.45.00/- per piece.",
        "Customer Name :  Asha patel  For TITAN COMPANY LTD",
    ]

    func testReadsCoinBill() throws {
        let bill = BillParser().parse(lines: Self.lines)
        XCTAssertEqual(bill.itemType, .coin)
        XCTAssertEqual(bill.purity, .k24)
        XCTAssertEqual(bill.billNumber, "DOC/I/MAB/998")
        XCTAssertEqual(bill.netWeight, 1.0)
        XCTAssertEqual(bill.grossWeight, 1.0)
        // Change 1: the shop's printed rates for that day, per purity.
        XCTAssertEqual(bill.billRates[.k24], 14388.97)
        XCTAssertEqual(bill.billRates[.k22], 13190.00)
        XCTAssertEqual(bill.billRates[.k18], 10791.79)
        XCTAssertEqual(bill.billRates[.k14], 8393.59)
        XCTAssertEqual(bill.ratePerGram, 14388.97)
        // Change 2: amounts read from the table row using the bill's own maths.
        XCTAssertEqual(bill.makingCharges, 719.45)
        XCTAssertEqual(try XCTUnwrap(bill.goldValue), 14388.97, accuracy: 0.01)
        XCTAssertEqual(try XCTUnwrap(bill.gstAmount), 453.26, accuracy: 0.01)
        XCTAssertEqual(try XCTUnwrap(bill.gstPercent), 3.0, accuracy: 0.05)
        XCTAssertEqual(bill.totalAmount, 15562)
        XCTAssertNil(bill.huid)
        XCTAssertEqual(bill.customerName, "Asha Patel")
        let day = Calendar(identifier: .gregorian).dateComponents([.day, .month, .year], from: try XCTUnwrap(bill.billDate))
        XCTAssertEqual([day.day, day.month, day.year], [6, 11, 2026])
    }

    func testPublishedRatesDoNotFoolPurityOn22KBill() {
        var lines = Self.lines
        lines[10] = "602821ZWPAAW00  G*- 22Karat  1N  10.000  0.000  10.000  138495.00  6595.00  0.00  2077.43  2077.43  142649.86"
        lines[11] = "BANGLE  71131910  0.000"
        let bill = BillParser().parse(lines: lines)
        XCTAssertEqual(bill.purity, .k22)
        XCTAssertEqual(bill.ratePerGram, 13190.00)
        XCTAssertEqual(bill.netWeight, 10)
        XCTAssertEqual(bill.makingCharges, 6595)
    }
}
