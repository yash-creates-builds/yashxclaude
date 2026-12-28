import Foundation
import JewelCore
import ValuationEngine

/// Pure calculation for the Net Worth screen (easy to unit-test).
struct NetWorthViewModel {
    struct Slice: Identifiable {
        let id: String
        let label: String
        let value: Double
        let share: Double
        let count: Int
    }

    enum Grouping: String, CaseIterable, Identifiable {
        case owner, type, purity
        var id: String { rawValue }
    }

    let summary: PortfolioSummary
    let byOwner: [Slice]
    let byType: [Slice]
    let byPurity: [Slice]

    init(items: [JewelItem], rate24k: Double?, deductionPercent: Double) {
        guard let rate24k else {
            summary = .empty
            byOwner = []
            byType = []
            byPurity = []
            return
        }
        summary = ValuationEngine.summarize(items.map(\.valuationInput), rate24k: rate24k, deductionPercent: deductionPercent)

        let unassigned = String(localized: "Not assigned")
        var ownerNames: [String: String] = [:]
        let ownerInputs: [(key: String, input: ValuationInput)] = items.map { item in
            let key = item.owner?.uuid.uuidString ?? "none"
            ownerNames[key] = item.owner?.name ?? unassigned
            return (key: key, input: item.valuationInput)
        }
        byOwner = ValuationEngine.breakdown(ownerInputs, rate24k: rate24k).map {
            Slice(id: $0.key, label: ownerNames[$0.key] ?? unassigned, value: $0.value, share: $0.share, count: $0.itemCount)
        }
        byType = ValuationEngine.breakdown(items.map { (key: $0.type, input: $0.valuationInput) }, rate24k: rate24k).map {
            Slice(id: $0.key.rawValue, label: $0.key.localizedName, value: $0.value, share: $0.share, count: $0.itemCount)
        }
        byPurity = ValuationEngine.breakdown(items.map { (key: $0.purity, input: $0.valuationInput) }, rate24k: rate24k).map {
            Slice(id: $0.key.rawValue, label: $0.key.longLabel, value: $0.value, share: $0.share, count: $0.itemCount)
        }
    }

    func slices(for grouping: Grouping) -> [Slice] {
        switch grouping {
        case .owner: byOwner
        case .type: byType
        case .purity: byPurity
        }
    }
}
