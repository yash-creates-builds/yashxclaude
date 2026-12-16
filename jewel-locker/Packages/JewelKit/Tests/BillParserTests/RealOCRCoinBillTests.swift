import XCTest
import JewelCore
@testable import BillParser

/// Real text-recognition output (Tesseract 5, 300 dpi) of a Tanishq 1 gm 24K coin invoice, 6 Nov 2026.
/// Kept exactly as recognised, including OCR mistakes ("14388,97", "1,000" for 1.000, "DOC//MAB/998").
/// The customer's real name and phone number were replaced with made-up ones.
final class RealOCRCoinBillTests: XCTestCase {
    static let lines: [String] = [
        "CUSTOMER COPY",
        "TAX INVOICE DOC//MAB/998 Date : 06/11/2026 5:27 pm",
        "TITAN COMPANY LTD",
        "03, Shilp Satved, Near Sindhubhavan Community Hall,Sindhu Bhavan Marg, Cn MER DETANE:",
        "Asha patel",
        "Bodakdev, Ahmedabad.",
        "ee ee iar",
        "F GSTIN : 24 AAACTS131 A123 Ahmadabad City - 380054, GUJARAT",
        "State Co de: 24 Phone Number : 9000000000",
        "CIN : L74999TZ1984PLC001456 PICKS MEE TROROOETES TO",
        "Standard Rate of 24 Karat/22 Karat/18 Karat/14 Karat Gold Rs: 14388,97 Rs/13190.00 Rs/10791.79 Rs/8393.59 Rs/ Standard Rate of 95.00% Purity Platinum Rs: 6,055.00",
        "Variant no/ Purity Net Gross Net Stone Net Metal Gross Making Charges (Rs.) Scheme* Product",
        "Product description HSN Qty Product Weight Weight Product Discount SGST CGST Value",
        "/Fineness Weight (Carats/grams) (grams) Price (Rs.) (1.50%) — {1,50%) {Rs.)",
        "(grams) (Rs,)",
        "60282 1ZWPAAWOO G*- 24Karat 0,000",
        "COINS 1000 71141910 IN 1,000 0.000 1,000 15108,42 719.45 0.00 226,63 226,63 15561.68",
        ". 719.45 226.63",
        "Total 1N 1,000 0.000 1.000 15108,42 0.00 226.63 15561.68",
        "Total Qty Purchased 1N Product Total Value 15561.68 ;",
        "Payment Details Additional Other Charges",
        "Payment Mode Amount (Rs) | Other charges: 6.00",
        "cc : 15,562.00 | Total Other charges value 0.00",
        "Total Amount Paid 15,562.00 | Net invoice values 15,562.00",
        ";",
        "Total Amount to be paid 15,562.00",
        "Value in words :- Rupees fifteen thousand five hundred and",
        "sixty-two Only",
        "1, Please note that, the net amount includes Metal Value, Cost of Stones (Precious, Non Precious and other material Charges). Product Making Charges/Wastage Charges, GST and other taxes (as applicable) Upon",
        "specific request detailed statement will be provided.",
        "2. Weight verified and Received product in good condition.",
        "3. | hereby confirm the purity, weight and value of *CN(Credit Note) & have read & accepted all terms and conditions of said CN & further acknowledge the amount state is correct and accurate,",
        "4. NA- Not applicable, since the product is sold by piece / number.",
        "5. If other (non- precious/semiprecious) materials are included in the product, the product gross weight is inclusive of other material weight.",
        "6, The consumer can get the purity of hallmarked jewlery / artifacts verified from any of the BIS recognised A&H centre",
        "7. The list of A & H recognised centre along with address & contact details is available on the website www.bis.gov.in",
        "8. Hallmarking Charges is Rs.45.00/- per piece.",
        "Read / Understood and agreed to the terms and conditions overleaf",
        "Customer Name : Asha patel For TITAN COMPANY LTD",
        "Customer Signature Authorised Signato",
        "i)",
        ") E&OE See Overleaf",
        "TITAN COMPANY LIMITED, \"Integrity #193, Veerasandra, Electronics City P.O.-Off Hosur Main Road, Bangalore 560100,India,Tel +91 80 67047000 ,Fax +91 80 67046262",
        "“G/P/S - Gold/Platinum/Silver = *HM - Hallmark",
        ": “Titan Company Ltd., gives cognizance only to computer generated tax invoice”",
        "Please note that, the net amount includes Gold Value, Cost of Stones, Product Making Charges/Wastage Charges, GST and other taxes (as applicable). Upon specific request",
        "detailed statement will be provided.",
        "RnR EMINENT i ihe nan ah",
        "Regd. Office: Titan Company Ltd., No.3, SIPCOT Industrial Complex, Hosur-6351 26, TN, India.",
        ". Ig",
    ]

    func testRealOCRBill() throws {
        let bill = BillParser().parse(lines: Self.lines)
        XCTAssertEqual(bill.itemType, .coin)
        XCTAssertEqual(bill.purity, .k24)
        XCTAssertEqual(bill.customerName, "Asha Patel")
        XCTAssertEqual(bill.billNumber, "DOC//MAB/998")
        XCTAssertEqual(bill.billRates[.k24], 14388.97)
        XCTAssertEqual(bill.ratePerGram, 14388.97)
        XCTAssertEqual(bill.netWeight, 1.0)
        XCTAssertEqual(bill.grossWeight, 1.0)
        XCTAssertEqual(bill.stoneWeight, 0.0)
        XCTAssertEqual(bill.makingCharges, 719.45)
        XCTAssertEqual(try XCTUnwrap(bill.goldValue), 14388.97, accuracy: 0.01)
        XCTAssertEqual(try XCTUnwrap(bill.gstAmount), 453.26, accuracy: 0.01)
        XCTAssertEqual(bill.totalAmount, 15562)
        let day = Calendar(identifier: .gregorian).dateComponents([.day, .month, .year], from: try XCTUnwrap(bill.billDate))
        XCTAssertEqual([day.day, day.month, day.year], [6, 11, 2026])
    }

    func testOCRCommaDecimalsAreRepaired() {
        XCTAssertEqual(BillParser.fixOCRDecimals("Rs: 14388,97 Rs/13190.00"), "Rs: 14388.97 Rs/13190.00")
        XCTAssertEqual(BillParser.fixOCRDecimals("IN 1,000 0.000 1,000 15108,42 226,63"), "IN 1.000 0.000 1.000 15108.42 226.63")
        XCTAssertEqual(BillParser.fixOCRDecimals("Total 1,25,000.00 paid 15,562.00"), "Total 1,25,000.00 paid 15,562.00")
    }
}
