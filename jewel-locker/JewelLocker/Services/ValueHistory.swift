import Foundation
import SwiftData
import ValuationEngine

/// Saves today's family total (at most one point per day) for the value-over-time chart.
enum ValueHistory {
    @MainActor
    static func recordToday(in context: ModelContext, rate24k: Double?) {
        guard let rate24k, rate24k > 0,
              let items = try? context.fetch(FetchDescriptor<JewelItem>()), !items.isEmpty else { return }
        let total = ValuationEngine.summarize(items.map(\.valuationInput), rate24k: rate24k).totalValue
        let key = ValueSnapshot.key(for: .now)
        let descriptor = FetchDescriptor<ValueSnapshot>(predicate: #Predicate { $0.dayKey == key })
        if let existing = try? context.fetch(descriptor).first {
            existing.totalValue = total
            existing.rate24k = rate24k
            existing.itemCount = items.count
            existing.date = .now
        } else {
            context.insert(ValueSnapshot(dayKey: key, date: .now, totalValue: total, rate24k: rate24k, itemCount: items.count))
        }
        try? context.save()
    }
}
