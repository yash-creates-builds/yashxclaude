import Foundation
import SwiftData
import ValuationEngine

/// Saves today's family total (one point per day) for the value-over-time chart.
enum ValueHistory {
    @MainActor
    static func recordToday(in context: ModelContext, rate24k: Double?) {
        guard let rate24k, rate24k > 0,
              let items = try? context.fetch(FetchDescriptor<JewelItem>()) else { return }
        let total = ValuationEngine.summarize(items.map(\.valuationInput), rate24k: rate24k).totalValue
        let key = ValueSnapshot.key(for: .now)
        let descriptor = FetchDescriptor<ValueSnapshot>(predicate: #Predicate { $0.dayKey == key })
        if let existing = try? context.fetch(descriptor).first {
            // Nothing changed → don't save (this also runs after every save, so it must not loop).
            guard existing.totalValue != total || existing.itemCount != items.count || existing.rate24k != rate24k else { return }
            existing.totalValue = total
            existing.rate24k = rate24k
            existing.itemCount = items.count
            existing.date = .now
        } else {
            guard !items.isEmpty else { return }
            context.insert(ValueSnapshot(dayKey: key, date: .now, totalValue: total, rate24k: rate24k, itemCount: items.count))
        }
        do { try context.save() } catch { LockerStore.log.error("Saving value history failed: \(error.localizedDescription, privacy: .public)") }
    }
}
