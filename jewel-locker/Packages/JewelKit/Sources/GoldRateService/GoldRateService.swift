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
    /// The rate published before `lastRates` (a different day or session), for the daily change.
    public var previousRates: GoldRates?
    /// When we last *tried* to fetch (success or failure). Used for throttling and backoff.
    public var lastAttempt: Date?
    /// When we last fetched successfully. Used for the refresh interval and staleness — never the
    /// publication date, which can be days old on weekends and holidays.
    public var lastSuccessfulFetch: Date?
    /// Failures in a row since the last success (drives exponential backoff).
    public var consecutiveFailures: Int
    public var manual: ManualRate?

    public init(lastRates: GoldRates? = nil, lastAttempt: Date? = nil, manual: ManualRate? = nil,
                previousRates: GoldRates? = nil, lastSuccessfulFetch: Date? = nil, consecutiveFailures: Int = 0) {
        self.lastRates = lastRates
        self.previousRates = previousRates
        self.lastAttempt = lastAttempt
        self.lastSuccessfulFetch = lastSuccessfulFetch
        self.consecutiveFailures = consecutiveFailures
        self.manual = manual
    }

    private enum CodingKeys: String, CodingKey {
        case lastRates, previousRates, lastAttempt, lastSuccessfulFetch, consecutiveFailures, manual
    }

    /// Tolerates caches written by older versions (missing keys).
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        lastRates = try c.decodeIfPresent(GoldRates.self, forKey: .lastRates)
        previousRates = try c.decodeIfPresent(GoldRates.self, forKey: .previousRates)
        lastAttempt = try c.decodeIfPresent(Date.self, forKey: .lastAttempt)
        lastSuccessfulFetch = try c.decodeIfPresent(Date.self, forKey: .lastSuccessfulFetch)
        consecutiveFailures = try c.decodeIfPresent(Int.self, forKey: .consecutiveFailures) ?? 0
        manual = try c.decodeIfPresent(ManualRate.self, forKey: .manual)
    }
}

public protocol RateCacheStore: Sendable {
    func load() -> CachedRateState
    func save(_ state: CachedRateState)
}

/// Stores the last rate + timestamps in UserDefaults (small, non-sensitive).
/// Holds only the suite name (a `String`), so it is genuinely `Sendable`; UserDefaults itself is thread-safe.
public struct UserDefaultsRateCache: RateCacheStore {
    private let suiteName: String?
    private let key: String

    /// `suiteName` nil = `UserDefaults.standard`; pass an App Group id to share with widgets.
    public init(suiteName: String? = nil, key: String = "goldRate.cache.v1") {
        self.suiteName = suiteName
        self.key = key
    }

    private var defaults: UserDefaults { suiteName.flatMap(UserDefaults.init(suiteName:)) ?? .standard }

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
    // @unchecked: all access to `state` goes through `lock`.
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
///
/// Concurrency: concurrent callers share one in-flight fetch, and the cache is re-read after every `await`,
/// so a manual rate set while a fetch is running is never overwritten.
public actor GoldRateService {
    private let config: GoldRateConfig
    private let cache: RateCacheStore
    private let http: HTTPClient
    private let now: @Sendable () -> Date
    private var inFlight: Task<GoldRates, Error>?

    /// Calendar for market days: Indian rates are published on IST working days.
    static let marketCalendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Kolkata") ?? TimeZone(secondsFromGMT: 19_800)!
        return calendar
    }()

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
    ///
    /// Throttling: a normal call fetches only when `refreshInterval` has passed since the last *successful fetch*;
    /// after failures it waits `retryBaseDelay × 2^(failures−1)` (capped at `refreshInterval`). `forceRefresh`
    /// skips both but still waits `minimumForceInterval` after the previous attempt.
    public func snapshot(forceRefresh: Bool = false) async -> RateSnapshot {
        let state = cache.load()
        guard config.isConfigured else { return snapshot(from: state, fetchFailed: false) }

        let task: Task<GoldRates, Error>
        if let running = inFlight {
            task = running
        } else {
            guard shouldFetch(state, force: forceRefresh) else { return snapshot(from: state, fetchFailed: false) }
            task = Task { try await self.runFetch() }
            inFlight = task
        }

        do {
            _ = try await task.value
            var result = snapshot(from: cache.load(), fetchFailed: false)
            if result.source == .cached { result.source = .live }
            return result
        } catch where Self.isCancellation(error) {
            // Cancelled (view went away, app suspended) — not an outage. Show what we have, no "offline" warning.
            return snapshot(from: cache.load(), fetchFailed: false)
        } catch {
            return snapshot(from: cache.load(), fetchFailed: true)
        }
    }

    /// "My jeweller's rate today" — e.g. 22K at ₹7,050/g. A rate that is not a positive, finite number is ignored
    /// (the current snapshot is returned unchanged).
    public func setManualRate(_ rate: Double, purity: Purity) -> RateSnapshot {
        var state = cache.load()
        guard rate.isFinite, rate > 0 else { return snapshot(from: state, fetchFailed: false) }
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

    func shouldFetch(_ state: CachedRateState, force: Bool) -> Bool {
        let current = now()
        func elapsed(since date: Date?) -> TimeInterval? {
            guard let date else { return nil }
            let seconds = current.timeIntervalSince(date)
            return seconds >= 0 ? seconds : nil // clock moved back: treat as unknown
        }
        if let sinceAttempt = elapsed(since: state.lastAttempt), sinceAttempt < config.minimumForceInterval {
            return false
        }
        if force { return true }
        if state.consecutiveFailures > 0, let sinceAttempt = elapsed(since: state.lastAttempt) {
            let exponent = Double(min(state.consecutiveFailures - 1, 16))
            let backoff = min(config.refreshInterval, config.retryBaseDelay * pow(2, exponent))
            if sinceAttempt < backoff { return false }
        }
        guard let sinceSuccess = elapsed(since: state.lastSuccessfulFetch) else { return true }
        return sinceSuccess >= config.refreshInterval
    }

    /// Runs one fetch and records the outcome. Re-reads the cache after the network `await`
    /// so changes made meanwhile (e.g. `setManualRate`) are kept.
    private func runFetch() async throws -> GoldRates {
        defer { inFlight = nil }
        let attemptAt = now()
        do {
            let fresh = try await fetch()
            var state = cache.load()
            if let old = state.lastRates, old.updatedAt != fresh.updatedAt || old.session != fresh.session,
               old.perGram24k != fresh.perGram24k
                || !Self.marketCalendar.isDate(old.updatedAt, inSameDayAs: fresh.updatedAt) {
                state.previousRates = old
            }
            state.lastRates = fresh
            state.lastAttempt = attemptAt
            state.lastSuccessfulFetch = now()
            state.consecutiveFailures = 0
            cache.save(state)
            return fresh
        } catch where Self.isCancellation(error) {
            throw error
        } catch {
            var state = cache.load()
            state.lastAttempt = attemptAt
            state.consecutiveFailures += 1
            cache.save(state)
            throw error
        }
    }

    static func isCancellation(_ error: Error) -> Bool {
        if error is CancellationError { return true }
        if let urlError = error as? URLError, urlError.code == .cancelled { return true }
        return false
    }

    func snapshot(from state: CachedRateState, fetchFailed: Bool) -> RateSnapshot {
        var warnings: [RateWarning] = []
        if !config.isConfigured { warnings.append(.notConfigured) }
        if fetchFailed { warnings.append(.offline) }

        if let manual = state.manual, isToday(manual.enteredAt) {
            // When the user overrides, show their number for their purity; derive the others.
            var rates = GoldRates(perGram24k: manual.perGram24k, updatedAt: manual.enteredAt, sourceName: "Your jeweller")
            if manual.enteredPurity == .k22 { rates.perGram22k = manual.enteredRate }
            if manual.enteredPurity == .k18 { rates.perGram18k = manual.enteredRate }
            return RateSnapshot(rates: rates, source: .manual, warnings: [])
        }

        guard let rates = state.lastRates else {
            return RateSnapshot(rates: nil, source: .none, warnings: warnings)
        }
        if isStale(rates, state: state) { warnings.append(.stale) }
        return RateSnapshot(rates: rates, source: .cached, warnings: warnings, previous: state.previousRates)
    }

    /// Stale = at least one trading day (Mon–Fri, IST) has passed without a newer rate *and* the rate is older than
    /// `staleAfter`. A Friday rate on Sunday is fresh. If we fetched successfully within `staleAfter` and only
    /// one or two trading days are missing, the source simply hasn't published (holiday) — not stale either.
    func isStale(_ rates: GoldRates, state: CachedRateState) -> Bool {
        let current = now()
        let missed = Self.missedTradingDays(publishedAt: rates.updatedAt, now: current)
        guard missed >= 1, current.timeIntervalSince(rates.updatedAt) > config.staleAfter else { return false }
        if let fetched = state.lastSuccessfulFetch, current.timeIntervalSince(fetched) < config.staleAfter,
           current >= fetched, missed <= 2 {
            return false
        }
        return true
    }

    /// Weekdays (IST) strictly after the publication day and strictly before today.
    static func missedTradingDays(publishedAt: Date, now: Date) -> Int {
        let calendar = marketCalendar
        let published = calendar.startOfDay(for: publishedAt)
        let today = calendar.startOfDay(for: now)
        guard today > published else { return 0 }
        let span = calendar.dateComponents([.day], from: published, to: today).day ?? 0
        if span > 60 { return span } // way out of date; exact count doesn't matter
        var count = 0
        var day = published
        for _ in 1..<max(span, 1) {
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
            let weekday = calendar.component(.weekday, from: day)
            if weekday != 1 && weekday != 7 { count += 1 }
        }
        return count
    }

    func request(_ url: URL) -> URLRequest {
        var request = URLRequest(url: url)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.timeoutInterval = 15
        return request
    }

    func fetch() async throws -> GoldRates {
        guard let base = config.baseURL, config.isConfigured else { throw GoldRateError.notConfigured }
        let key = config.apiKey ?? ""
        var request: URLRequest
        switch config.format {
        case .ibja:
            return try await fetchIBJA(base: base, key: key)
        case .goldAPI:
            request = self.request(base.appendingPathComponent("XAU").appendingPathComponent("INR"))
            request.setValue(key, forHTTPHeaderField: "x-access-token")
        case .simple:
            request = self.request(base)
            request.setValue(key, forHTTPHeaderField: "x-api-key")
        }
        let (data, response) = try await http.data(for: request)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw GoldRateError.badResponse(status: http.statusCode)
        }
        return try Self.decode(data, format: config.format, fallbackDate: now())
    }

    func fetchIBJA(base: URL, key: String) async throws -> GoldRates {
        func get(_ path: String) async throws -> Data {
            var request = self.request(base.appendingPathComponent(path))
            if !key.isEmpty { request.setValue(key, forHTTPHeaderField: "x-api-key") }
            let (data, response) = try await http.data(for: request)
            if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
                throw GoldRateError.badResponse(status: http.statusCode)
            }
            return data
        }
        let gold = try await get("latest")
        let silver: Data?
        do {
            silver = try await get("silver/latest") // silver is a bonus; gold alone is enough
        } catch where Self.isCancellation(error) {
            throw error
        } catch {
            silver = nil
        }
        return try Self.decodeIBJA(gold: gold, silver: silver, fallbackDate: now(),
                                   goldUnit: config.goldUnit, silverUnit: config.silverUnit)
    }

    /// Plausible 999 gold price per gram (₹). Guards against a feed changing its units.
    static let plausibleGoldPerGram: ClosedRange<Double> = 2_000...500_000
    static let plausibleSilverPerGram: ClosedRange<Double> = 20...20_000

    /// The benchmark feed publishes an AM (opening) and PM (closing) rate on working days; we use PM when it exists.
    /// Units come from the config (default: gold per 10 g, silver per kg); a result outside the plausible per-gram
    /// range is rejected instead of being shown 10× off.
    public static func decodeIBJA(gold: Data, silver: Data?, fallbackDate: Date,
                                  goldUnit: GoldRateConfig.QuoteUnit = .per10Gram,
                                  silverUnit: GoldRateConfig.QuoteUnit = .perKg) throws -> GoldRates {
        guard let g = try JSONSerialization.jsonObject(with: gold) as? [String: Any] else { throw GoldRateError.unreadable }
        let s = silver.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:]
        func value(_ json: [String: Any], _ key: String) -> Double? {
            let raw: Double?
            if let n = json[key] as? NSNumber { raw = n.doubleValue }
            else if let text = json[key] as? String { raw = Double(text.replacingOccurrences(of: ",", with: "").trimmingCharacters(in: .whitespaces)) }
            else { raw = nil }
            return raw.flatMap { $0.isFinite && $0 > 0 ? $0 : nil }
        }
        let session = value(g, "lblGold999_PM") != nil ? "PM" : "AM"
        func goldPerGram(_ purity: String) -> Double? {
            value(g, "lblGold\(purity)_\(session)").map { $0 / goldUnit.grams }
        }
        guard let r24 = goldPerGram("999"), plausibleGoldPerGram.contains(r24) else { throw GoldRateError.unreadable }
        let silverSession = value(s, "lblSilver999_PM") != nil ? "PM" : "AM"
        let silver = value(s, "lblSilver999_\(silverSession)").map { $0 / silverUnit.grams }
            .flatMap { plausibleSilverPerGram.contains($0) ? $0 : nil }
        let date = (g["date"] as? String).flatMap(parseDate).map { min($0, fallbackDate) } ?? fallbackDate
        return GoldRates(perGram24k: r24, perGram22k: goldPerGram("916"), perGram18k: goldPerGram("750"),
                         perGramSilver999: silver, updatedAt: date, sourceName: GoldRates.indicativeSourceName,
                         session: session)
    }

    /// DateFormatter is thread-safe for parsing on iOS 7+ / macOS 10.9+; these are configured once and never mutated.
    private final class Formatters: @unchecked Sendable {
        let all: [DateFormatter]
        init() {
            all = ["yyyy-MM-dd'T'HH:mm:ss.SSSZ", "yyyy-MM-dd'T'HH:mm:ssZ", "yyyy-MM-dd", "dd/MM/yyyy", "dd-MM-yyyy", "dd MMM yyyy"]
                .map { pattern in
                    let formatter = DateFormatter()
                    formatter.locale = Locale(identifier: "en_US_POSIX")
                    formatter.calendar = Calendar(identifier: .gregorian)
                    formatter.timeZone = GoldRateService.marketCalendar.timeZone
                    formatter.dateFormat = pattern
                    return formatter
                }
        }
    }
    private static let formatters = Formatters()

    static func parseDate(_ text: String) -> Date? {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        for formatter in formatters.all {
            if let date = formatter.date(from: trimmed) { return date }
        }
        return nil
    }

    /// `timestamp` (goldapi) and `updatedAt` (simple) are Unix **seconds**.
    public static func decode(_ data: Data, format: GoldRateConfig.Format, fallbackDate: Date) throws -> GoldRates {
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw GoldRateError.unreadable
        }
        func number(_ key: String) -> Double? {
            let raw: Double?
            if let n = json[key] as? NSNumber { raw = n.doubleValue }
            else if let s = json[key] as? String { raw = Double(s) }
            else { raw = nil }
            return raw.flatMap { $0.isFinite && $0 > 0 ? $0 : nil }
        }
        let keys: (k24: String, k22: String, k18: String, time: String) = switch format {
        case .goldAPI: ("price_gram_24k", "price_gram_22k", "price_gram_18k", "timestamp")
        case .simple, .ibja: ("rate24k", "rate22k", "rate18k", "updatedAt")
        }
        guard let r24 = number(keys.k24) else { throw GoldRateError.unreadable }
        var date = fallbackDate
        if let seconds = number(keys.time) {
            date = min(Date(timeIntervalSince1970: seconds), fallbackDate)
        }
        return GoldRates(perGram24k: r24, perGram22k: number(keys.k22), perGram18k: number(keys.k18),
                         perGramSilver999: number("rateSilver999"), updatedAt: date,
                         sourceName: format == .goldAPI ? "International spot" : (json["source"] as? String))
    }
}
