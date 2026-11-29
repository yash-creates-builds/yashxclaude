import Foundation
import JewelCore

/// Everything we could read off a jewellery bill. Every field is optional:
/// the form shows what we found and the user fills in / corrects the rest.
public struct ParsedBill: Equatable, Sendable {
    public var jewellerName: String?
    /// Whose name the bill is made out to ("Customer Name : Asha Patel"). Used to file the piece under that person.
    public var customerName: String?
    public var billNumber: String?
    public var billDate: Date?
    public var itemDescription: String?
    public var itemType: JewelleryType?
    public var purity: Purity?
    public var grossWeight: Double?
    public var stoneWeight: Double?
    public var netWeight: Double?
    /// Gold rate per gram printed on the bill (for the bill's purity).
    public var ratePerGram: Double?
    public var goldValue: Double?
    public var makingCharges: Double?
    public var makingPercent: Double?
    public var wastageAmount: Double?
    public var wastagePercent: Double?
    public var stoneCharges: Double?
    public var gstAmount: Double?
    public var gstPercent: Double?
    public var totalAmount: Double?
    public var huid: String?
    /// Rates the shop printed on the bill for that day ("Standard Rate of 24K/22K/…"), per gram.
    public var billRates: [Purity: Double] = [:]

    public init() {}

    /// How many useful fields were read — used to decide whether to say "We read your bill" or "Please fill in".
    public var foundFieldCount: Int {
        let values: [Any?] = [
            jewellerName, customerName, billNumber, billDate, itemType, purity, grossWeight, stoneWeight, netWeight,
            ratePerGram, goldValue, makingCharges, makingPercent, wastageAmount, wastagePercent,
            stoneCharges, gstAmount, totalAmount, huid,
        ]
        let rateCount = billRates.isEmpty ? 0 : 1
        return values.compactMap { $0 }.count + rateCount
    }
}
