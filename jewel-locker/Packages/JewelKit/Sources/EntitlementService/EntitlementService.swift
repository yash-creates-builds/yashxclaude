import Foundation

/// "Locker Plus" features. v1 is completely free (`isPlus` is always true),
/// but every Plus feature already asks the gate, so paid tiers later = a config change.
public enum PlusFeature: String, CaseIterable, Sendable {
    case unlimitedItems
    case iCloudBackup
    case familyVault
    case unlimitedProofPDFs
    case insuranceReport
    case priceAlerts
}

public struct FeatureGate: Sendable, Equatable {
    public var isPlus: Bool
    public var freeItemLimit: Int
    public var freeProofPDFLimit: Int
    /// Features available without Plus (e.g. during a promotion, or features that become free later).
    public var freeFeatures: Set<PlusFeature>

    public init(isPlus: Bool, freeItemLimit: Int = 15, freeProofPDFLimit: Int = 3, freeFeatures: Set<PlusFeature> = []) {
        self.isPlus = isPlus
        self.freeItemLimit = freeItemLimit
        self.freeProofPDFLimit = freeProofPDFLimit
        self.freeFeatures = freeFeatures
    }

    /// Plus unlocks everything; otherwise only the features listed in `freeFeatures`.
    public func isUnlocked(_ feature: PlusFeature) -> Bool { isPlus || freeFeatures.contains(feature) }

    public func canAddItem(currentCount: Int) -> Bool {
        isUnlocked(.unlimitedItems) || currentCount < freeItemLimit
    }

    /// nil = unlimited.
    public func remainingFreeItems(currentCount: Int) -> Int? {
        isUnlocked(.unlimitedItems) ? nil : max(0, freeItemLimit - currentCount)
    }

    public func canExportProof(exportedSoFar: Int) -> Bool {
        isUnlocked(.unlimitedProofPDFs) || exportedSoFar < freeProofPDFLimit
    }
}

/// Where the app gets its entitlements. Phase 2 adds a StoreKit 2 implementation of this protocol.
public protocol EntitlementProviding: Sendable {
    var gate: FeatureGate { get }
}

/// v1: everything unlocked. Flip `EntitlementConfig.v1IsPlus` (or Info.plist `LockerPlusForAll`) to test the free tier.
public struct StaticEntitlementService: EntitlementProviding {
    public let gate: FeatureGate

    public init(isPlus: Bool = EntitlementConfig.v1IsPlus) {
        gate = FeatureGate(isPlus: isPlus)
    }

    /// Reads `LockerPlusForAll` (Bool) from Info.plist, defaulting to true.
    public static func fromBundle(_ bundle: Bundle = .main) -> StaticEntitlementService {
        let flag = bundle.object(forInfoDictionaryKey: "LockerPlusForAll") as? Bool
        return StaticEntitlementService(isPlus: flag ?? EntitlementConfig.v1IsPlus)
    }
}

public enum EntitlementConfig {
    /// v1 launch: 100% free.
    public static let v1IsPlus = true
}
