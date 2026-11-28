import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import JewelCore

// MARK: - Abstractions (swap in fakes for tests)

public protocol HTTPClient: Sendable {
    func data(for request: URLRequest) async throws -> (Data, URLResponse)
}

/// Default client backed by URLSession.
public struct URLSessionHTTPClient: HTTPClient {
    private let session: URLSession
    public init(session: URLSession = .shared) { self.session = session }
    public func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        try await session.data(for: request, delegate: nil)
    }
}

public struct CachedRateState: Codable, Equatable, Sendable {
    public var lastRates: GoldRates?
    public var lastAttempt: Date?
    public var manual: ManualRate?

    public init(lastRates: GoldRates? = nil, lastAttempt: Date? = nil, manual: ManualRate? = nil) {
        self.lastRates = lastRates
        self.lastAttempt = lastAttempt
        self.manual = manual
    }
}

public protocol RateCacheStore: Sendable {
    func load() -> CachedRateState
    func save(_ state: CachedRateState)
}

/// Stores the last rate + timestamp in UserDefaults (small, non-sensitive).
public final class UserDefaultsRateCache: RateCacheStore, @unchecked Sendable {
    private let defaults: UserDefaults
    private let key: String

    public init(defaults: UserDefaults = .standard, key: String = "goldRate.cache.v1") {
        self.defaults = defaults
        self.key = key
    }

    public func load() -> CachedRateState {
        guard let data = defaults.data(forKey: key),
              let state = try? JSONDecoder().decode(CachedRateState.self, from: data) else { return CachedRateState() }
        return state
    }

    public func save(_ state: CachedRateState) {
        if let data = try? JSONEncoder().encode(state) { defaults.set(data, forKey: key) }
    }
}

public final class InMemoryRateCache: RateCacheStore, @unchecked Sendable {
    private let lock = NSLock()
    private var state: CachedRateState
    public init(_ state: CachedRateState = CachedRateState()) { self.state = state }
    public func load() -> CachedRateState { lock.lock(); defer { lock.unlock() }; return state }
    public func save(_ state: CachedRateState) { lock.lock(); self.state = state; lock.unlock() }
}

public enum GoldRateError: Error, Equatable {
    case notConfigured
    case badResponse(status: Int)
    case unreadable
}

// MARK: - Service

/// Fetches 24K/22K/18K INR-per-gram rates, caches them, and applies the user's manual override.
///
/// Priority: manual rate entered today → fresh API rate → saved rate (with warning) → nothing.
public actor GoldRateService {
    private let config: GoldRateConfig
    private let cache: RateCacheStore
    private let http: HTTPClient
    private let now: @Sendable () -> Date

    public init(config: GoldRateConfig, cache: RateCacheStore = UserDefaultsRateCache(),
                http: HTTPClient = URLSessionHTTPClient(), now: @escaping @Sendable () -> Date = { Date() }) {
        self.config = config
        self.cache = cache
        self.http = http
        self.now = now
    }

    /// Best rate available without touching the network (for instant first paint).
    public func cachedSnapshot() -> RateSnapshot {
        snapshot(from: cache.load(), fetchFailed: false)
    }

    /// Refreshes from the API if due (or forced) and returns the rate the app should use.
    public func snapshot(forceRefresh: Bool = false) async -> RateSnapshot {
        var state = cache.load()
        guard config.isConfigured else { return snapshot(from: state, fetchFailed: false) }

        let lastUpdate = state.lastRates?.updatedAt ?? .distantPast
        let isDue = now().timeIntervalSince(lastUpdate) >= config.refreshInterval
        guard forceRefresh || isDue else { return snapshot(from: state, fetchFailed: false) }

        do {
            let fresh = try await fetch()
            state.lastRates = fresh
            state.lastAttempt = now()
            cache.save(state)
            var result = snapshot(from: state, fetchFailed: false)
            if result.source == .cached { result.source = .live }
            return result
        } catch {
            state.lastAttempt = now()
            cache.save(state)
            return snapshot(from: state, fetchFailed: true)
        }
    }

    /// "My jeweller's rate today" — e.g. 22K at ₹7,050/g.
    public func setManualRate(_ rate: Double, purity: Purity) -> RateSnapshot {
        var state = cache.load()
        state.manual = ManualRate(enteredRate: rate, purity: purity, at: now())
        cache.save(state)
        return snapshot(from: state, fetchFailed: false)
    }

    public func clearManualRate() -> RateSnapshot {
        var state = cache.load()
        state.manual = nil
        cache.save(state)
        return snapshot(from: state, fetchFailed: false)
    }

    public func manualRate() -> ManualRate? {
        guard let manual = cache.load().manual, isToday(manual.enteredAt) else { return nil }
        return manual
    }

    // MARK: Internals

    func isToday(_ date: Date) -> Bool {
        Calendar.current.isDate(date, inSameDayAs: now())
    }

    func snapshot(from state: CachedRateState, fetchFailed: Bool) -> RateSnapshot {
        var warnings: [RateWarning] = []
        if !config.isConfigured { warnings.append(.notConfigured) }
        if fetchFailed { warnings.append(.offline) }

        if let manual = state.manual, isToday(manual.enteredAt) {
            // When the user overrides, show their number for their purity; derive the others.
            var rates = GoldRates(perGram24k: manual.perGram24k, updatedAt: manual.enteredAt)
            if manual.enteredPurity == .k22 { rates.perGram22k = manual.enteredRate }
            if manual.enteredPurity == .k18 { rates.perGram18k = manual.enteredRate }
            return RateSnapshot(rates: rates, source: .manual, warnings: [])
        }

        guard let rates = state.lastRates else {
            return RateSnapshot(rates: nil, source: .none, warnings: warnings)
        }
        if now().timeIntervalSince(rates.updatedAt) > config.staleAfter { warnings.append(.stale) }
        return RateSnapshot(rates: rates, source: .cached, warnings: warnings)
    }

    func fetch() async throws -> GoldRates {
        guard let base = config.baseURL, let key = config.apiKey, !key.isEmpty else { throw GoldRateError.notConfigured }
        var request: URLRequest
        switch config.format {
        case .goldAPI:
            request = URLRequest(url: base.appendingPathComponent("XAU").appendingPathComponent("INR"))
            request.setValue(key, forHTTPHeaderField: "x-access-token")
        case .simple:
            request = URLRequest(url: base)
            request.setValue(key, forHTTPHeaderField: "x-api-key")
        }
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.timeoutInterval = 15

        let (data, response) = try await http.data(for: request)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw GoldRateError.badResponse(status: http.statusCode)
        }
        return try Self.decode(data, format: config.format, fallbackDate: now())
    }

    public static func decode(_ data: Data, format: GoldRateConfig.Format, fallbackDate: Date) throws -> GoldRates {
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw GoldRateError.unreadable
        }
        func number(_ key: String) -> Double? {
            if let n = json[key] as? NSNumber { return n.doubleValue }
            if let s = json[key] as? String { return Double(s) }
            return nil
        }
        let keys: (k24: String, k22: String, k18: String, time: String) = switch format {
        case .goldAPI: ("price_gram_24k", "price_gram_22k", "price_gram_18k", "timestamp")
        case .simple: ("rate24k", "rate22k", "rate18k", "updatedAt")
        }
        guard let r24 = number(keys.k24), r24 > 0 else { throw GoldRateError.unreadable }
        var date = fallbackDate
        if let t = number(keys.time), t > 0 {
            // Accept seconds or milliseconds.
            let seconds = t > 10_000_000_000 ? t / 1000 : t
            date = min(Date(timeIntervalSince1970: seconds), fallbackDate)
        }
        return GoldRates(perGram24k: r24, perGram22k: number(keys.k22), perGram18k: number(keys.k18), updatedAt: date)
    }
}
