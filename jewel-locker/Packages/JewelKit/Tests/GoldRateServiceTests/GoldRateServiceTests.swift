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
    let config = GoldRateConfig(baseURL: URL(string: "https://example.com/api"), apiKey: "test")
    let now = Date(timeIntervalSince1970: 1_764_000_000)

    func testDecodesGoldAPI() throws {
        let json = #"{"price_gram_24k": 7650.5, "price_gram_22k": 7010.1, "price_gram_18k": 5737.9, "timestamp": 1763990000}"#
        let rates = try GoldRateService.decode(Data(json.utf8), format: .goldAPI, fallbackDate: now)
        XCTAssertEqual(rates.perGram24k, 7650.5)
        XCTAssertEqual(rates.perGram22k, 7010.1)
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

    func testManualRateWinsForToday() async {
        let fixedNow = now
        let service = GoldRateService(config: .notConfigured, cache: InMemoryRateCache(),
                                      http: FakeHTTP(body: ""), now: { fixedNow })
        let snapshot = await service.setManualRate(7010, purity: .k22)
        XCTAssertEqual(snapshot.source, .manual)
        XCTAssertEqual(snapshot.rates?.perGram24k ?? 0, 7010 / 0.916, accuracy: 0.01)
    }

    func testNotConfiguredWithNoCache() async {
        let service = GoldRateService(config: .notConfigured, cache: InMemoryRateCache(), http: FakeHTTP(body: ""))
        let snapshot = await service.snapshot()
        XCTAssertEqual(snapshot.source, .none)
        XCTAssertTrue(snapshot.warnings.contains(.notConfigured))
    }
}
