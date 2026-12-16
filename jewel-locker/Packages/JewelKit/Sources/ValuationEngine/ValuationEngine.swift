import Foundation
import JewelCore

/// One piece of jewellery, as the valuation engine sees it. Gold only — stones are never valued.
public struct ValuationInput: Sendable, Equatable {
    public var netWeight: Double
    public var purity: Purity
    /// What the family paid (bill total incl. making, wastage, stones and GST), if known.
    public var purchasePrice: Double?
    /// The gold-only part of the purchase bill (net weight × bill rate, before making / GST), if known.
    /// Lets the app show a like-for-like "gold value then vs now" figure next to the all-in gain.
    public var purchaseGoldValue: Double?

    public init(netWeight: Double, purity: Purity, purchasePrice: Double? = nil, purchaseGoldValue: Double? = nil) {
        self.netWeight = netWeight
        self.purity = purity
        self.purchasePrice = purchasePrice
        self.purchaseGoldValue = purchaseGoldValue
    }
}

public struct PortfolioSummary: Sendable, Equatable {
    public var itemCount: Int
    public var totalValue: Double
    public var resaleValue: Double
    public var deductionPercent: Double
    public var totalNetWeight: Double
    /// 999-equivalent (24K) weight: Σ net weight × purity factor.
    public var fineGoldWeight: Double
    /// Sum of purchase prices for the items that have one.
    public var purchaseTotal: Double
    /// Today's value of only those items that have a purchase price (so the gain compares like with like).
    public var valueOfPricedItems: Double
    public var pricedItemCount: Int
    /// Σ gold-only purchase values (`ValuationInput.purchaseGoldValue`) for items that have one.
    public var purchaseGoldTotal: Double = 0
    /// Today's gold value of only those items that have a `purchaseGoldValue`.
    public var valueOfGoldPricedItems: Double = 0
    public var goldPricedItemCount: Int = 0

    /// Today's **melt (gold) value** minus the **all-in price paid** (which includes making, wastage, stones and
    /// GST that are never recovered on resale). It is therefore usually negative for recent purchases — label it
    /// as "gold value today vs what you paid", not as a market gain. See `goldOnlyGain` for a like-for-like figure.
    public var gain: Double? { pricedItemCount > 0 ? valueOfPricedItems - purchaseTotal : nil }
    public var gainPercent: Double? {
        guard pricedItemCount > 0, purchaseTotal > 0 else { return nil }
        return (valueOfPricedItems - purchaseTotal) / purchaseTotal * 100
    }

    /// Change in the **gold component only**: today's gold value − the gold value on the purchase bills
    /// (making / GST excluded on both sides). nil when no item has a gold-only purchase value.
    public var goldOnlyGain: Double? { goldPricedItemCount > 0 ? valueOfGoldPricedItems - purchaseGoldTotal : nil }
    public var goldOnlyGainPercent: Double? {
        guard goldPricedItemCount > 0, purchaseGoldTotal > 0 else { return nil }
        return (valueOfGoldPricedItems - purchaseGoldTotal) / purchaseGoldTotal * 100
    }

    public static let empty = PortfolioSummary(
        itemCount: 0, totalValue: 0, resaleValue: 0, deductionPercent: ValuationEngine.defaultDeductionPercent,
        totalNetWeight: 0, fineGoldWeight: 0, purchaseTotal: 0, valueOfPricedItems: 0, pricedItemCount: 0
    )
}

public struct BreakdownEntry<Key: Hashable & Sendable>: Sendable, Identifiable {
    public var key: Key
    public var value: Double
    /// 0…1 share of the total.
    public var share: Double
    public var itemCount: Int
    public var id: Key { key }
}

public enum ValuationEngine {
    public static let defaultDeductionPercent = 8.0
    /// ± spread used to show the resale *range* around the deduction (e.g. 8% → 5%…11%).
    public static let defaultResaleSpread = 3.0

    /// value = net weight × purity factor × 999 (24K) reference rate per gram. 24K's factor is 1.0, so a
    /// 10 g 24K coin at ₹7,000/g is worth exactly ₹70,000.
    public static func value(netWeight: Double, purity: Purity, rate24k: Double) -> Double {
        max(0, netWeight) * purity.factor * max(0, rate24k)
    }

    public static func value(of input: ValuationInput, rate24k: Double) -> Double {
        value(netWeight: input.netWeight, purity: input.purity, rate24k: rate24k)
    }

    /// Market rate per gram for a purity, derived from the 24K rate.
    public static func ratePerGram(for purity: Purity, rate24k: Double) -> Double {
        rate24k * purity.factor
    }

    /// resale = value × (1 − deduction%).
    public static func resale(value: Double, deductionPercent: Double) -> Double {
        let d = min(max(deductionPercent, 0), 100)
        return value * (1 - d / 100)
    }

    public static func resaleRange(value: Double, deductionPercent: Double,
                                   spread: Double = defaultResaleSpread) -> ClosedRange<Double> {
        let low = resale(value: value, deductionPercent: deductionPercent + spread)
        let high = resale(value: value, deductionPercent: max(deductionPercent - spread, 0))
        return min(low, high)...max(low, high)
    }

    public static func summarize(_ items: [ValuationInput], rate24k: Double,
                                 deductionPercent: Double = defaultDeductionPercent) -> PortfolioSummary {
        var summary = PortfolioSummary.empty
        summary.itemCount = items.count
        summary.deductionPercent = deductionPercent
        for item in items {
            let itemValue = value(of: item, rate24k: rate24k)
            summary.totalValue += itemValue
            summary.totalNetWeight += max(0, item.netWeight)
            summary.fineGoldWeight += max(0, item.netWeight) * item.purity.factor
            if let price = item.purchasePrice, price > 0 {
                summary.purchaseTotal += price
                summary.valueOfPricedItems += itemValue
                summary.pricedItemCount += 1
            }
            if let gold = item.purchaseGoldValue, gold > 0 {
                summary.purchaseGoldTotal += gold
                summary.valueOfGoldPricedItems += itemValue
                summary.goldPricedItemCount += 1
            }
        }
        summary.resaleValue = resale(value: summary.totalValue, deductionPercent: deductionPercent)
        return summary
    }

    /// Groups items by any key (owner, type, purity) and returns value + share, biggest first.
    public static func breakdown<Key: Hashable & Sendable>(
        _ items: [(key: Key, input: ValuationInput)], rate24k: Double
    ) -> [BreakdownEntry<Key>] {
        var values: [Key: Double] = [:]
        var counts: [Key: Int] = [:]
        var order: [Key] = []
        for item in items {
            if values[item.key] == nil { order.append(item.key) }
            values[item.key, default: 0] += value(of: item.input, rate24k: rate24k)
            counts[item.key, default: 0] += 1
        }
        let total = values.values.reduce(0, +)
        return order.map { key in
            let v = values[key] ?? 0
            return BreakdownEntry(key: key, value: v, share: total > 0 ? v / total : 0, itemCount: counts[key] ?? 0)
        }
        .sorted { $0.value > $1.value }
    }
}
