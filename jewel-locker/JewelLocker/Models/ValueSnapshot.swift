import Foundation
import SwiftData

/// One point on the "value over time" chart — the family's total, saved at most once a day.
@Model
final class ValueSnapshot {
    @Attribute(.unique) var dayKey: String
    var date: Date
    var totalValue: Double
    var rate24k: Double
    var itemCount: Int

    init(dayKey: String, date: Date, totalValue: Double, rate24k: Double, itemCount: Int) {
        self.dayKey = dayKey
        self.date = date
        self.totalValue = totalValue
        self.rate24k = rate24k
        self.itemCount = itemCount
    }

    static func key(for date: Date) -> String {
        let c = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }
}
