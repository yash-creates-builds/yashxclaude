import Foundation
import JewelCore

/// One piece of jewellery, as the valuation engine sees it. Gold only — stones are never valued.
public struct ValuationInput: Sendable, Equatable {
    public var netWeight: Double
    public var purity: Purity
    /// What the family paid (bill total), if known.
    public var purchasePrice: Double?

    public init(netWeight: Double, purity: Purity, purchasePrice: Double? = nil) {
        self.netWeight = netWeight
        self.purity = purity
        self.purchasePrice = purchasePrice
    }
}

public struct PortfolioSummary: Sendable, Equatable {
    public var itemCount: Int
    public var totalValue: Double
    public var resaleValue: Double
    public var deductionPercent: Double
    public var totalNetWeight: Double
    /// Pure-gold (24K-equivalent) weight: Σ net weight × purity factor.
    public var fineGoldWeight: Double
    /// Sum of purchase prices for the items that have one.
    public var purchaseTotal: Double
    /// Today's value of only those items that have a purchase price (so the gain compares like with like).
    public var valueOfPricedItems: Double
    public var pricedItemCount: Int

    public var gain: Double? { pricedItemCount > 0 ? valueOfPricedItems - purchaseTotal : nil }
    public var gainPercent: Double? {
        guard pricedItemCount > 0, purchaseTotal > 0 else { return nil }
        return (valueOfPricedItems - purchaseTotal) / purchaseTotal * 100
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

    /// value = net weight × purity factor × 24K rate per gram.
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
