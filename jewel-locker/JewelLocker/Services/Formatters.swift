import Foundation
import JewelCore
import GoldRateService

enum Formatters {
    static func relative(_ date: Date, now: Date = .now) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .full
        if now.timeIntervalSince(date) < 60 { return String(localized: "just now") }
        return formatter.localizedString(for: date, relativeTo: now)
    }

    static func day(_ date: Date) -> String {
        date.formatted(date: .abbreviated, time: .omitted)
    }

    /// "updated 2 hours ago" / "your jeweller's rate, today" / "saved rate".
    static func rateSourceLine(_ snapshot: RateSnapshot) -> String {
        guard let rates = snapshot.rates else { return String(localized: "No gold rate yet") }
        let when = relative(rates.updatedAt)
        switch snapshot.source {
        case .manual: return String(localized: "Your jeweller's rate · \(when)")
        case .live, .cached:
            if let name = rates.sourceName {
                let label = rates.session.map { "\(name) \($0)" } ?? name
                return String(localized: "\(label) rate · \(Formatters.day(rates.updatedAt))")
            }
            return snapshot.source == .live ? String(localized: "Live rate · updated \(when)")
                                            : String(localized: "Saved rate · updated \(when)")
        case .none: return String(localized: "No gold rate yet")
        }
    }

    /// For the PDF header: "24K ₹7,650/g · Live rate · updated 2 hours ago".
    static func rateLineForPDF(_ snapshot: RateSnapshot) -> String {
        guard let rates = snapshot.rates else { return String(localized: "No gold rate yet") }
        return "24K \(IndianMoney.full(rates.perGram24k))/gm · \(rateSourceLine(snapshot))"
    }
}
