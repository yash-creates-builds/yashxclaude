import Foundation
import Observation
import EntitlementService
import GoldRateService

/// App-wide services, injected with `.environment(...)`.
@Observable
@MainActor
final class AppEnvironment {
    let rates: RatesStore
    let account = AccountStore()
    let lock = LockController()
    let entitlements: EntitlementProviding

    var gate: FeatureGate { entitlements.gate }

    init(rateService: GoldRateService = GoldRateService(config: .load()),
         entitlements: EntitlementProviding = StaticEntitlementService.fromBundle()) {
        rates = RatesStore(service: rateService)
        self.entitlements = entitlements
    }
}

/// UserDefaults keys for small preferences.
enum SettingsKey {
    static let onboardingDone = "onboardingDone"
    static let hideValues = "hideValues"
    static let appLockEnabled = "appLockEnabled"
    static let deductionPercent = "deductionPercent"
    static let proofExportCount = "proofExportCount"
    static let iCloudSync = "iCloudSync"
}
