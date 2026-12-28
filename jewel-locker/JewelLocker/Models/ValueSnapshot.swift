import Foundation
import SwiftData

extension SchemaV1 {
    /// One point on the "value over time" chart — the family's total, saved at most once a day.
    /// Kept only on this phone (its own store, not synced), so two iPhones never fight over the same day.
    @Model
    final class ValueSnapshot {
        var dayKey: String = ""
        var date: Date = Date.distantPast
        var totalValue: Double = 0
        var rate24k: Double = 0
        var itemCount: Int = 0

        init(dayKey: String, date: Date, totalValue: Double, rate24k: Double, itemCount: Int) {
            self.dayKey = dayKey
            self.date = date
            self.totalValue = totalValue
            self.rate24k = rate24k
            self.itemCount = itemCount
        }
    }
}

extension ValueSnapshot {
    /// "2026-12-16" in India time, so a day means the same thing everywhere.
    static func key(for date: Date) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Kolkata") ?? .current
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }
}
