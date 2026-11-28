import Foundation
import Observation
import JewelCore
import GoldRateService
import BillChecker

/// UI-facing wrapper around GoldRateService.
@Observable
@MainActor
final class RatesStore {
    private(set) var snapshot: RateSnapshot = .empty
    private(set) var manual: ManualRate?
    private(set) var isRefreshing = false
    private let service: GoldRateService

    init(service: GoldRateService) {
        self.service = service
    }

    var rate24k: Double? { snapshot.rates?.perGram24k }
    var hasRate: Bool { rate24k != nil }

    var marketReference: MarketReference? {
        guard let rates = snapshot.rates else { return nil }
        return MarketReference(rate24k: rates.perGram24k, date: rates.updatedAt)
    }

    func loadCached() async {
        snapshot = await service.cachedSnapshot()
        manual = await service.manualRate()
    }

    func refresh(force: Bool = false) async {
        guard !isRefreshing else { return }
        isRefreshing = true
        snapshot = await service.snapshot(forceRefresh: force)
        manual = await service.manualRate()
        isRefreshing = false
    }

    func setManual(_ rate: Double, purity: Purity) async {
        snapshot = await service.setManualRate(rate, purity: purity)
        manual = await service.manualRate()
    }

    func clearManual() async {
        snapshot = await service.clearManualRate()
        manual = nil
        await refresh()
    }
}
