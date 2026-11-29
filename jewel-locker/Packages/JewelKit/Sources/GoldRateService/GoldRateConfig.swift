import Foundation

/// API settings. Read from `Config.plist` in the app bundle — never hard-coded.
/// Copy `Config.example.plist` → `Config.plist` and fill in your key (Config.plist is git-ignored).
public struct GoldRateConfig: Sendable, Equatable {
    public enum Format: String, Sendable {
        /// goldapi.io style: GET {base}/XAU/INR, header `x-access-token`,
        /// JSON `price_gram_24k`, `price_gram_22k`, `price_gram_18k`, `timestamp`.
        case goldAPI = "goldapi"
        /// Your own endpoint: GET {base}, header `x-api-key`,
        /// JSON `{ "rate24k": 7650.5, "rate22k": 7010, "rate18k": 5740, "updatedAt": 1732780800 }`.
        case simple
        /// IBJA (India Bullion and Jewellers Association) benchmark rates — India's reference price,
        /// used by RBI (Sovereign Gold Bonds) and banks (gold loans). Includes import duty, excludes GST.
        /// GET {base}/latest and {base}/silver/latest. JSON keys: lblGold999_AM/_PM, lblGold916_…, lblGold750_…,
        /// lblSilver999_AM/_PM, date. Gold is quoted per 10 g, silver per kg (converted to per gram here).
        /// No key needed for the open IBJA mirror; a licensed feed can put its key in GoldRateAPIKey (sent as x-api-key).
        case ibja
    }

    public var baseURL: URL?
    public var apiKey: String?
    public var format: Format
    /// Don't call the API more often than this (seconds).
    public var refreshInterval: TimeInterval
    /// After this long a saved rate is shown with a "may be out of date" warning.
    public var staleAfter: TimeInterval

    public init(baseURL: URL?, apiKey: String?, format: Format = .goldAPI,
                refreshInterval: TimeInterval = 60 * 60, staleAfter: TimeInterval = 24 * 60 * 60) {
        self.baseURL = baseURL
        self.apiKey = apiKey
        self.format = format
        self.refreshInterval = refreshInterval
        self.staleAfter = staleAfter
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
        let base = (plist["GoldRateBaseURL"] as? String).flatMap { $0.isEmpty ? nil : URL(string: $0) }
        let key = (plist["GoldRateAPIKey"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        let format = (plist["GoldRateFormat"] as? String).flatMap(Format.init(rawValue:)) ?? .ibja
        let refresh = (plist["GoldRateRefreshMinutes"] as? Double).map { $0 * 60 } ?? 60 * 60
        return GoldRateConfig(baseURL: base, apiKey: key, format: format, refreshInterval: refresh)
    }
}
