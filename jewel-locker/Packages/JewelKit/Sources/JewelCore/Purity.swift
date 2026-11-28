import Foundation

/// Gold purity. `factor` is the share of pure gold used in valuation.
public enum Purity: String, CaseIterable, Codable, Sendable, Identifiable, Hashable {
    case k24 = "24K"
    case k22 = "22K"
    case k18 = "18K"
    case k14 = "14K"

    public var id: String { rawValue }

    /// Purity factor used by the ValuationEngine (PRD: 24K=0.999, 22K=0.916, 18K=0.750, 14K=0.585).
    public var factor: Double {
        switch self {
        case .k24: return 0.999
        case .k22: return 0.916
        case .k18: return 0.750
        case .k14: return 0.585
        }
    }

    /// BIS hallmark fineness number, e.g. "916" for 22K.
    public var hallmarkCode: String {
        switch self {
        case .k24: return "999"
        case .k22: return "916"
        case .k18: return "750"
        case .k14: return "585"
        }
    }

    public var karat: Int {
        switch self {
        case .k24: return 24
        case .k22: return 22
        case .k18: return 18
        case .k14: return 14
        }
    }

    public init?(karat: Int) {
        switch karat {
        case 24: self = .k24
        case 22: self = .k22
        case 18: self = .k18
        case 14: self = .k14
        default: return nil
        }
    }

    public init?(hallmark: String) {
        switch hallmark.trimmingCharacters(in: .whitespaces) {
        case "999", "995", "24": self = .k24
        case "916", "22": self = .k22
        case "750", "18": self = .k18
        case "585", "14": self = .k14
        default: return nil
        }
    }
}
