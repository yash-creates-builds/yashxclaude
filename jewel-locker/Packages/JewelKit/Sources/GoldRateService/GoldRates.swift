import Foundation
import JewelCore

/// INR per gram. 24K is always present; 22K/18K are kept when the API gives them (for display).
/// Valuation always uses 24K × purity factor so every number in the app agrees.
public struct GoldRates: Codable, Equatable, Sendable {
    public var perGram24k: Double
    public var perGram22k: Double?
    public var perGram18k: Double?
    /// Fine silver (999) per gram, when the source gives it.
    public var perGramSilver999: Double?
    public var updatedAt: Date
    /// Who published the rate, shown in the app: "IBJA", "Your jeweller"…
    public var sourceName: String?
    /// e.g. "PM" for IBJA's afternoon (closing) rate.
    public var session: String?

    public init(perGram24k: Double, perGram22k: Double? = nil, perGram18k: Double? = nil, perGramSilver999: Double? = nil,
                updatedAt: Date, sourceName: String? = nil, session: String? = nil) {
        self.perGram24k = perGram24k
        self.perGram22k = perGram22k
        self.perGram18k = perGram18k
        self.perGramSilver999 = perGramSilver999
        self.updatedAt = updatedAt
        self.sourceName = sourceName
        self.session = session
    }

    /// Rate for display. Uses the API's own 22K/18K number when given, else 24K × factor.
    public func displayRate(for purity: Purity) -> Double {
        switch purity {
        case .k22: return perGram22k ?? perGram24k * purity.factor
        case .k18: return perGram18k ?? perGram24k * purity.factor
        default: return perGram24k * purity.factor
        }
    }
}

public enum RateSource: String, Codable, Sendable {
    /// Fetched just now from the configured API.
    case live
    /// Last good rate saved on the phone.
    case cached
    /// "My jeweller's rate today", typed by the user.
    case manual
    /// No rate available at all.
    case none
}

public enum RateWarning: String, Sendable, Equatable {
    /// Couldn't reach the API — showing the last saved rate.
    case offline
    /// No API set up in Config.plist — ask the user for their jeweller's rate.
    case notConfigured
    /// Saved rate is more than a day old.
    case stale
}

public struct RateSnapshot: Sendable, Equatable {
    public var rates: GoldRates?
    public var source: RateSource
    public var warnings: [RateWarning]
    /// The rate published before this one (for the ▲/▼ change), when known.
    public var previous: GoldRates?

    public init(rates: GoldRates?, source: RateSource, warnings: [RateWarning] = [], previous: GoldRates? = nil) {
        self.rates = rates
        self.source = source
        self.warnings = warnings
        self.previous = previous
    }

    public static let empty = RateSnapshot(rates: nil, source: .none, warnings: [])
}

/// The user's "My jeweller's rate today". Valid for the calendar day it was entered.
public struct ManualRate: Codable, Equatable, Sendable {
    /// Stored as the 24K equivalent so valuation stays consistent.
    public var perGram24k: Double
    /// What the user actually typed, and for which purity (to show it back).
    public var enteredRate: Double
    public var enteredPurity: Purity
    public var enteredAt: Date

    public init(enteredRate: Double, purity: Purity, at date: Date) {
        self.enteredRate = enteredRate
        self.enteredPurity = purity
        self.enteredAt = date
        self.perGram24k = enteredRate / purity.factor
    }
}
