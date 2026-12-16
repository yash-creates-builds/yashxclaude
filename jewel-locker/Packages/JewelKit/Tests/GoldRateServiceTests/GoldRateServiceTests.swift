import XCTest
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import JewelCore
@testable import GoldRateService

private struct FakeHTTP: HTTPClient {
    var body: String
    var status = 200
    var fail = false
    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        if fail { throw URLError(.notConnectedToInternet) }
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
        return (Data(body.utf8), response)
    }
}

final class GoldRateServiceTests: XCTestCase {
    let config = GoldRateConfig(baseURL: URL(string: "https://example.com/api"), apiKey: "test", format: .goldAPI)
    let now = Date(timeIntervalSince1970: 1_764_000_000)

    func testDecodesGoldAPI() throws {
        let json = #"{"price_gram_24k": 7650.5, "price_gram_22k": 7010.1, "price_gram_18k": 5737.9, "timestamp": 1763990000}"#
        let rates = try GoldRateService.decode(Data(json.utf8), format: .goldAPI, fallbackDate: now)
        XCTAssertEqual(rates.perGram24k, 7650.5)
        XCTAssertEqual(rates.perGram22k, 7010.1)
    }

    func testDecodesIBJAPerTenGramsAndPerKg() throws {
        // IBJA closing (PM) benchmark, 27 Nov 2026: 24K ₹1,26,299 / 10 g, 22K ₹1,15,690, 18K ₹94,724; silver per kg.
        let gold = #"{"date":"27/11/2026","lblGold999_AM":"126100","lblGold999_PM":"126299","lblGold916_PM":"115690","lblGold750_PM":"94724","lblGold585_PM":"73885"}"#
        let silver = #"{"date":"27/11/2026","lblSilver999_AM":"153900","lblSilver999_PM":"154000"}"#
        let rates = try GoldRateService.decodeIBJA(gold: Data(gold.utf8), silver: Data(silver.utf8), fallbackDate: now)
        XCTAssertEqual(rates.perGram24k, 12629.9, accuracy: 0.001)
        XCTAssertEqual(try XCTUnwrap(rates.perGram22k), 11569.0, accuracy: 0.001)
        XCTAssertEqual(try XCTUnwrap(rates.perGram18k), 9472.4, accuracy: 0.001)
        XCTAssertEqual(try XCTUnwrap(rates.perGramSilver999), 154.0, accuracy: 0.001)
        XCTAssertEqual(rates.sourceName, GoldRates.indicativeSourceName)
        XCTAssertFalse(rates.sourceName?.contains("IBJA") ?? true)
        XCTAssertEqual(rates.session, "PM")
    }

    func testIBJAUsesAMWhenNoClosingRateYet() throws {
        let gold = #"{"lblGold999_AM":"12610.50","lblGold999_PM":""}"#  // already per gram
        let rates = try GoldRateService.decodeIBJA(gold: Data(gold.utf8), silver: nil, fallbackDate: now, goldUnit: .perGram)
        XCTAssertEqual(rates.perGram24k, 12610.5, accuracy: 0.001)
        XCTAssertEqual(rates.session, "AM")
        XCTAssertNil(rates.perGramSilver999)
    }

    func testIBJANeedsNoKey() {
        let config = GoldRateConfig(baseURL: URL(string: "https://example.com"), apiKey: nil, format: .ibja)
        XCTAssertTrue(config.isConfigured)
    }

    func testLiveThenOfflineFallsBackToCache() async {
        let cache = InMemoryRateCache()
        let fixedNow = now
        let live = GoldRateService(config: config, cache: cache,
                                   http: FakeHTTP(body: #"{"price_gram_24k": 7600}"#), now: { fixedNow })
        let first = await live.snapshot(forceRefresh: true)
        XCTAssertEqual(first.source, .live)
        XCTAssertEqual(first.rates?.perGram24k, 7600)

        let offline = GoldRateService(config: config, cache: cache, http: FakeHTTP(body: "", fail: true),
                                      now: { fixedNow.addingTimeInterval(2 * 24 * 3600) })
        let second = await offline.snapshot(forceRefresh: true)
        XCTAssertEqual(second.source, .cached)
        XCTAssertEqual(second.rates?.perGram24k, 7600)
        XCTAssertTrue(second.warnings.contains(.offline))
        XCTAssertTrue(second.warnings.contains(.stale))
    }

    func testRemembersPreviousRateForDailyChange() async {
        let cache = InMemoryRateCache()
        let day1 = now, day2 = now.addingTimeInterval(24 * 3600)
        let first = GoldRateService(config: config, cache: cache, http: FakeHTTP(body: #"{"price_gram_24k": 7600}"#), now: { day1 })
        _ = await first.snapshot(forceRefresh: true)
        let second = GoldRateService(config: config, cache: cache, http: FakeHTTP(body: #"{"price_gram_24k": 7642}"#), now: { day2 })
        let snapshot = await second.snapshot(forceRefresh: true)
        XCTAssertEqual(snapshot.rates?.perGram24k, 7642)
        XCTAssertEqual(snapshot.previous?.perGram24k, 7600)
    }

    func testManualRateWinsForToday() async throws {
        let fixedNow = now
        let service = GoldRateService(config: .notConfigured, cache: InMemoryRateCache(),
                                      http: FakeHTTP(body: ""), now: { fixedNow })
        let snapshot = await service.setManualRate(7010, purity: .k22)
        XCTAssertEqual(snapshot.source, .manual)
        XCTAssertEqual(try XCTUnwrap(snapshot.rates?.perGram24k), 7010 / 0.916, accuracy: 0.01)
    }

    func testNotConfiguredWithNoCache() async {
        let service = GoldRateService(config: .notConfigured, cache: InMemoryRateCache(), http: FakeHTTP(body: ""))
        let snapshot = await service.snapshot()
        XCTAssertEqual(snapshot.source, .none)
        XCTAssertTrue(snapshot.warnings.contains(.notConfigured))
    }
}
