import Foundation

/// API settings. Read from `Config.plist` in the app bundle — never hard-coded.
/// Copy `Config.example.plist` → `Config.plist` and fill in your values (Config.plist is git-ignored).
///
/// Security note: anything in the app bundle (including `GoldRateAPIKey`) can be extracted from the IPA by anyone.
/// Only put a key here that is fine to be public (rate-limited, read-only). For a paid feed, proxy it through your
/// own server and keep the real key there. The default `.ibja` format needs no key at all.
///
/// Plist keys: `GoldRateBaseURL`, `GoldRateAPIKey`, `GoldRateFormat` (goldapi | simple | ibja),
/// `GoldRateRefreshMinutes`, `GoldRateStaleHours`, `GoldRateGoldUnit` (gram | 10g), `GoldRateSilverUnit` (gram | kg).
public struct GoldRateConfig: Sendable, Equatable {
    public enum Format: String, Sendable {
        /// goldapi.io style: GET {base}/XAU/INR, header `x-access-token`,
        /// JSON `price_gram_24k`, `price_gram_22k`, `price_gram_18k`, `timestamp` (Unix seconds).
        case goldAPI = "goldapi"
        /// Your own endpoint: GET {base}, header `x-api-key`,
        /// JSON `{ "rate24k": 7650.5, "rate22k": 7010, "rate18k": 5740, "updatedAt": 1732780800 }` (Unix seconds).
        case simple
        /// Indian benchmark (bullion association) rate feed — includes import duty, excludes GST.
        /// GET {base}/latest and {base}/silver/latest. JSON keys: lblGold999_AM/_PM, lblGold916_…, lblGold750_…,
        /// lblSilver999_AM/_PM, date. Units are set by `goldUnit` / `silverUnit` (default: gold per 10 g, silver per kg).
        /// No key needed for the open mirror; a licensed feed can put its key in GoldRateAPIKey (sent as x-api-key).
        /// The internal name is kept for config compatibility; it is never shown to users.
        case ibja
    }

    /// How a feed quotes its numbers.
    public enum QuoteUnit: String, Sendable {
        case perGram = "gram"
        case per10Gram = "10g"
        case perKg = "kg"

        var grams: Double {
            switch self {
            case .perGram: return 1
            case .per10Gram: return 10
            case .perKg: return 1000
            }
        }
    }

    public var baseURL: URL?
    public var apiKey: String?
    public var format: Format
    /// Don't call the API more often than this (seconds) after a successful fetch.
    public var refreshInterval: TimeInterval
    /// A saved rate older than this (and missing at least one trading day) is shown with a "may be out of date"
    /// warning — unless we fetched successfully within this window (the source simply hasn't published).
    public var staleAfter: TimeInterval
    /// Even a forced refresh (pull-to-refresh) waits at least this long after the previous attempt.
    public var minimumForceInterval: TimeInterval
    /// First retry delay after a failure; doubles on each consecutive failure, capped at `refreshInterval`.
    public var retryBaseDelay: TimeInterval
    public var goldUnit: QuoteUnit
    public var silverUnit: QuoteUnit

    public init(baseURL: URL?, apiKey: String?, format: Format = .ibja,
                refreshInterval: TimeInterval = 60 * 60, staleAfter: TimeInterval = 24 * 60 * 60,
                minimumForceInterval: TimeInterval = 30, retryBaseDelay: TimeInterval = 60,
                goldUnit: QuoteUnit = .per10Gram, silverUnit: QuoteUnit = .perKg) {
        self.baseURL = baseURL
        self.apiKey = apiKey
        self.format = format
        self.refreshInterval = refreshInterval
        self.staleAfter = staleAfter
        self.minimumForceInterval = minimumForceInterval
        self.retryBaseDelay = retryBaseDelay
        self.goldUnit = goldUnit
        self.silverUnit = silverUnit
    }

    public var isConfigured: Bool {
        baseURL != nil && (format == .ibja || !(apiKey ?? "").isEmpty)
    }

    public static let notConfigured = GoldRateConfig(baseURL: nil, apiKey: nil)

    /// Loads `Config.plist` (falls back to `Config.example.plist`, which has no key → manual rates only).
    public static func load(from bundle: Bundle = .main) -> GoldRateConfig {
        let url = bundle.url(forResource: "Config", withExtension: "plist")
            ?? bundle.url(forResource: "Config.example", withExtension: "plist")
        guard let url, let data = try? Data(contentsOf: url) else { return .notConfigured }
        return load(plistData: data)
    }

    public static func load(plistData: Data) -> GoldRateConfig {
        guard let plist = try? PropertyListSerialization.propertyList(from: plistData, format: nil) as? [String: Any]
        else { return .notConfigured }
        func number(_ key: String) -> Double? {
            if let n = plist[key] as? NSNumber { return n.doubleValue }
            if let s = plist[key] as? String { return Double(s) }
            return nil
        }
        let base = (plist["GoldRateBaseURL"] as? String).flatMap { $0.isEmpty ? nil : URL(string: $0) }
        let key = (plist["GoldRateAPIKey"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        let format = (plist["GoldRateFormat"] as? String).flatMap(Format.init(rawValue:)) ?? .ibja
        let refresh = number("GoldRateRefreshMinutes").map { $0 * 60 } ?? 60 * 60
        let stale = number("GoldRateStaleHours").map { $0 * 3600 } ?? 24 * 60 * 60
        let goldUnit = (plist["GoldRateGoldUnit"] as? String).flatMap(QuoteUnit.init(rawValue:)) ?? .per10Gram
        let silverUnit = (plist["GoldRateSilverUnit"] as? String).flatMap(QuoteUnit.init(rawValue:)) ?? .perKg
        return GoldRateConfig(baseURL: base, apiKey: key, format: format, refreshInterval: max(60, refresh),
                              staleAfter: stale, goldUnit: goldUnit, silverUnit: silverUnit)
    }
}
