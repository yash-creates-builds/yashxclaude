import Foundation
import JewelCore

/// One piece of jewellery read from a bill's item table.
public struct ParsedItem: Equatable, Sendable {
    public var description: String?
    public var itemType: JewelleryType?
    public var purity: Purity?
    public var huid: String?
    public var grossWeight: Double?
    public var stoneWeight: Double?
    public var netWeight: Double?
    public var ratePerGram: Double?
    public var ratePerGramSource: RateProvenance?
    public var goldValue: Double?
    public var makingCharges: Double?
    public var wastageAmount: Double?
    public var stoneCharges: Double?
    /// This item's GST, when the row shows it.
    public var gstAmount: Double?
    /// The item's line amount **before tax** (gold + making + wastage + stones), when it can be told apart.
    public var amount: Double?

    public init() {}
}

/// Everything we could read off a jewellery bill. Every field is optional:
/// the form shows what we found and the user fills in / corrects the rest.
///
/// Multi-item bills: `items` lists every piece found. The single-item fields (`itemType`, `purity`, weights,
/// `ratePerGram`, `goldValue`, `makingCharges`, `huid`…) describe the **first (primary) item**, while
/// `gstAmount`, `totalAmount`, `discount`, `oldGoldExchange`… are for the **whole bill**.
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
    /// Grams (a stone weight printed in carats is converted: 1 ct = 0.2 g).
    public var stoneWeight: Double?
    public var netWeight: Double?
    /// Gold rate per gram for the primary item's purity. See `ratePerGramSource` for where it came from —
    /// when it is `.publishedBoardRate` it was copied from `billRates` and is not an independent reading.
    public var ratePerGram: Double?
    public var ratePerGramSource: RateProvenance?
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
    /// Every HUID found on the bill (one per hallmarked piece).
    public var huids: [String] = []
    /// Rates the shop printed on the bill for that day ("Standard Rate of 24K/22K/…"), per gram.
    public var billRates: [Purity: Double] = [:]
    /// Every item found in the bill's table (the first one is mirrored in the single-item fields above).
    public var items: [ParsedItem] = []

    /// Bill-level adjustments (positive numbers; `roundOff` keeps its sign).
    public var discount: Double?
    /// Value of old gold taken in exchange (reduces the amount payable, after GST).
    public var oldGoldExchange: Double?
    public var hallmarkingCharges: Double?
    public var otherCharges: Double?
    public var roundOff: Double?

    public init() {}

    /// Pre-tax amount of all items except the primary one, when every one of them is known.
    /// Pass it to `BillFacts.otherItemsAmount` so the total maths account for the whole bill.
    public var otherItemsAmount: Double? {
        guard items.count > 1 else { return nil }
        let others = items.dropFirst().map(\.amount)
        guard others.allSatisfy({ $0 != nil }) else { return nil }
        return others.compactMap { $0 }.reduce(0, +)
    }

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
