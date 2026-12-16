import XCTest
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import JewelCore
@testable import GoldRateService

/// Mutable test clock.
final class TestClock: @unchecked Sendable {
    private let lock = NSLock()
    private var value: Date
    init(_ date: Date) { value = date }
    var now: Date { lock.lock(); defer { lock.unlock() }; return value }
    func advance(_ seconds: TimeInterval) { lock.lock(); value += seconds; lock.unlock() }
}

/// Counts requests; can fail, throw cancellation, or take a while.
final class ScriptedHTTP: HTTPClient, @unchecked Sendable {
    enum Mode { case ok(String), fail, cancelled, urlCancelled }
    private let lock = NSLock()
    private var _mode: Mode
    private var _count = 0
    let delayNanoseconds: UInt64
    init(_ mode: Mode, delayNanoseconds: UInt64 = 0) { _mode = mode; self.delayNanoseconds = delayNanoseconds }
    var count: Int { lock.lock(); defer { lock.unlock() }; return _count }
    var mode: Mode {
        get { lock.lock(); defer { lock.unlock() }; return _mode }
        set { lock.lock(); _mode = newValue; lock.unlock() }
    }

    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        lock.lock(); _count += 1; let mode = _mode; lock.unlock()
        if delayNanoseconds > 0 { try? await Task.sleep(nanoseconds: delayNanoseconds) }
        switch mode {
        case .ok(let body):
            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (Data(body.utf8), response)
        case .fail: throw URLError(.notConnectedToInternet)
        case .cancelled: throw CancellationError()
        case .urlCancelled: throw URLError(.cancelled)
        }
    }
}

final class GoldRateServiceBehaviourTests: XCTestCase {
    let config = GoldRateConfig(baseURL: URL(string: "https://example.com/api"), apiKey: "k", format: .goldAPI)
    /// Wed 16 Dec 2026, 10:00 IST.
    let wednesday = Date(timeIntervalSince1970: 1_797_396_000)

    func istDate(_ y: Int, _ m: Int, _ d: Int, _ h: Int) -> Date {
        GoldRateService.marketCalendar.date(from: DateComponents(year: y, month: m, day: d, hour: h))!
    }

    func testThrottlesOnFetchTimeNotPublicationDate() async {
        let clock = TestClock(wednesday)
        // The feed's rate is three days old (published Sunday?) — that must not cause a refetch on every call.
        let old = Int(wednesday.timeIntervalSince1970) - 3 * 86_400
        let http = ScriptedHTTP(.ok(#"{"price_gram_24k": 14000, "timestamp": \#(old)}"#))
        let service = GoldRateService(config: config, cache: InMemoryRateCache(), http: http, now: { clock.now })
        _ = await service.snapshot()
        XCTAssertEqual(http.count, 1)
        clock.advance(60)
        _ = await service.snapshot()
        clock.advance(30 * 60)
        _ = await service.snapshot()
        XCTAssertEqual(http.count, 1)
        clock.advance(31 * 60)
        _ = await service.snapshot()
        XCTAssertEqual(http.count, 2)
        // Pull-to-refresh still respects a short minimum gap.
        clock.advance(5)
        _ = await service.snapshot(forceRefresh: true)
        XCTAssertEqual(http.count, 2)
        clock.advance(30)
        _ = await service.snapshot(forceRefresh: true)
        XCTAssertEqual(http.count, 3)
    }

    func testExponentialBackoffAfterFailures() async {
        let clock = TestClock(wednesday)
        let http = ScriptedHTTP(.fail)
        let cache = InMemoryRateCache()
        let service = GoldRateService(config: config, cache: cache, http: http, now: { clock.now })
        let first = await service.snapshot()
        XCTAssertTrue(first.warnings.contains(.offline))
        XCTAssertEqual(http.count, 1)
        clock.advance(30)
        let waiting = await service.snapshot()
        XCTAssertEqual(http.count, 1)            // within 60 s backoff
        XCTAssertFalse(waiting.warnings.contains(.offline))
        clock.advance(31)
        _ = await service.snapshot()
        XCTAssertEqual(http.count, 2)            // failure #2 → next wait 120 s
        clock.advance(100)
        _ = await service.snapshot()
        XCTAssertEqual(http.count, 2)
        clock.advance(21)
        http.mode = .ok(#"{"price_gram_24k": 14000}"#)
        let recovered = await service.snapshot()
        XCTAssertEqual(http.count, 3)
        XCTAssertEqual(recovered.source, .live)
        XCTAssertEqual(cache.load().consecutiveFailures, 0)
    }

    func testFridayRateIsNotStaleAtTheWeekend() async {
        let friday = istDate(2026, 12, 11, 15)
        let rates = GoldRates(perGram24k: 14_000, updatedAt: friday)
        func snapshot(at date: Date) async -> RateSnapshot {
            let service = GoldRateService(config: config, cache: InMemoryRateCache(CachedRateState(lastRates: rates)),
                                          http: ScriptedHTTP(.fail), now: { date })
            return await service.cachedSnapshot()
        }
        let sunday = await snapshot(at: istDate(2026, 12, 13, 20))
        XCTAssertFalse(sunday.warnings.contains(.stale))
        let mondayMorning = await snapshot(at: istDate(2026, 12, 14, 9))
        XCTAssertFalse(mondayMorning.warnings.contains(.stale))
        let wednesday = await snapshot(at: istDate(2026, 12, 16, 10))
        XCTAssertTrue(wednesday.warnings.contains(.stale)) // Monday and Tuesday missed
    }

    func testRecentSuccessfulFetchMeansSourceHasNothingNewer() async {
        // Holiday Monday: last published Friday, but we checked an hour ago → not stale.
        let rates = GoldRates(perGram24k: 14_000, updatedAt: istDate(2026, 12, 11, 15))
        let now = istDate(2026, 12, 15, 11)
        let state = CachedRateState(lastRates: rates, lastSuccessfulFetch: now.addingTimeInterval(-3600))
        let service = GoldRateService(config: config, cache: InMemoryRateCache(state), http: ScriptedHTTP(.fail), now: { now })
        let snapshot = await service.cachedSnapshot()
        XCTAssertFalse(snapshot.warnings.contains(.stale))
    }

    func testCancellationIsNotReportedAsOffline() async {
        for mode in [ScriptedHTTP.Mode.cancelled, .urlCancelled] {
            let cache = InMemoryRateCache()
            let service = GoldRateService(config: config, cache: cache, http: ScriptedHTTP(mode), now: { self.wednesday })
            let snapshot = await service.snapshot()
            XCTAssertFalse(snapshot.warnings.contains(.offline))
            XCTAssertEqual(cache.load().consecutiveFailures, 0)
        }
    }

    func testManualRateSetDuringFetchIsKept() async {
        let cache = InMemoryRateCache()
        let http = ScriptedHTTP(.ok(#"{"price_gram_24k": 14000}"#), delayNanoseconds: 200_000_000)
        let service = GoldRateService(config: config, cache: cache, http: http, now: { self.wednesday })
        async let refreshed = service.snapshot()
        try? await Task.sleep(nanoseconds: 50_000_000)
        _ = await service.setManualRate(12_500, purity: .k22)
        let result = await refreshed
        XCTAssertNotNil(cache.load().manual)
        XCTAssertEqual(cache.load().lastRates?.perGram24k, 14_000)
        XCTAssertEqual(result.source, .manual)
    }

    func testConcurrentCallersShareOneFetch() async {
        let http = ScriptedHTTP(.ok(#"{"price_gram_24k": 14000}"#), delayNanoseconds: 100_000_000)
        let service = GoldRateService(config: config, cache: InMemoryRateCache(), http: http, now: { self.wednesday })
        async let a = service.snapshot()
        async let b = service.snapshot()
        async let c = service.snapshot(forceRefresh: true)
        let results = await [a, b, c]
        XCTAssertEqual(http.count, 1)
        XCTAssertTrue(results.allSatisfy { $0.rates?.perGram24k == 14_000 })
    }

    func testInvalidManualRateIgnored() async {
        let service = GoldRateService(config: .notConfigured, cache: InMemoryRateCache(), http: ScriptedHTTP(.fail),
                                      now: { self.wednesday })
        let snapshot = await service.setManualRate(0, purity: .k22)
        XCTAssertNotEqual(snapshot.source, .manual)
        let nan = await service.setManualRate(.nan, purity: .k22)
        XCTAssertNotEqual(nan.source, .manual)
    }

    func testManual24KRateIsNotDividedBy0999() async {
        let service = GoldRateService(config: .notConfigured, cache: InMemoryRateCache(), http: ScriptedHTTP(.fail),
                                      now: { self.wednesday })
        let snapshot = await service.setManualRate(14_000, purity: .k24)
        XCTAssertEqual(snapshot.rates?.perGram24k, 14_000)
        XCTAssertEqual(snapshot.rates?.displayRate(for: .k24), 14_000)
    }

    func testIBJAUnitsAreExplicitAndImplausibleValuesRejected() {
        // A per-gram feed misread as per-10 g would give ₹1,261/g — rejected rather than shown 10× too low.
        let gold = #"{"lblGold999_PM":"12610.50"}"#
        XCTAssertThrowsError(try GoldRateService.decodeIBJA(gold: Data(gold.utf8), silver: nil, fallbackDate: wednesday))
    }

    func testOldCacheFormatStillDecodes() throws {
        let json = #"{"lastRates":{"perGram24k":7000,"updatedAt":0},"lastAttempt":0}"#
        let state = try JSONDecoder().decode(CachedRateState.self, from: Data(json.utf8))
        XCTAssertEqual(state.lastRates?.perGram24k, 7000)
        XCTAssertEqual(state.consecutiveFailures, 0)
        XCTAssertNil(state.lastSuccessfulFetch)
    }
}
