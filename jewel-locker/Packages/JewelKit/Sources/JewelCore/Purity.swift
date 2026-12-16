import Foundation

/// Gold purity (BIS hallmark grades, IS 1417).
///
/// Raw values are stored in the database — never change an existing one.
///
/// Two different numbers matter:
/// - `fineness` — the hallmark fineness (parts per thousand / 1000): 999 → 0.999, 916 → 0.916.
///   Use it to *show* purity ("99.9% gold").
/// - `factor` — the multiplier applied to the **999 reference rate** (the "24K rate" every Indian rate
///   board, IBJA and this app quote) to value this purity. The 999 rate already *is* the 24K price, so
///   24K (999) = 1.0. Lower grades follow the trade convention used by IBJA and jewellers' rate boards:
///   916 rate = 999 rate × 0.916, 750 rate = 999 rate × 0.750, and so on. 995 is quoted as
///   999 rate × 995/999.
public enum Purity: String, CaseIterable, Codable, Sendable, Identifiable, Hashable {
    case k24 = "24K"
    /// 24K at 995 fineness (bars / coins / some biscuits). Shown as "24K" with hallmark 995.
    case k24_995 = "24K-995"
    case k23 = "23K"
    case k22 = "22K"
    case k20 = "20K"
    case k18 = "18K"
    case k14 = "14K"
    case k9 = "9K"

    public var id: String { rawValue }

    /// The purities jewellery is normally sold in — a sensible default for pickers.
    public static let common: [Purity] = [.k24, .k22, .k18, .k14]

    /// Multiplier on the 999 (24K) reference rate used by the ValuationEngine. 24K = 1.0.
    public var factor: Double {
        switch self {
        case .k24: return 1.0
        case .k24_995: return 995.0 / 999.0
        default: return fineness
        }
    }

    /// Hallmark fineness as a fraction (999 → 0.999). For display, not for valuation against the 999 rate.
    public var fineness: Double {
        Double(hallmarkCode).map { $0 / 1000 } ?? 0
    }

    /// BIS hallmark fineness number, e.g. "916" for 22K.
    public var hallmarkCode: String {
        switch self {
        case .k24: return "999"
        case .k24_995: return "995"
        case .k23: return "958"
        case .k22: return "916"
        case .k20: return "833"
        case .k18: return "750"
        case .k14: return "585"
        case .k9: return "375"
        }
    }

    public var karat: Int {
        switch self {
        case .k24, .k24_995: return 24
        case .k23: return 23
        case .k22: return 22
        case .k20: return 20
        case .k18: return 18
        case .k14: return 14
        case .k9: return 9
        }
    }

    /// Short user-facing label: "24K", "22K"… (995 also reads "24K"; pair it with `hallmarkCode`).
    public var label: String { "\(karat)K" }

    /// 24 → `.k24` (999). Use `init?(hallmark:)` for "995".
    public init?(karat: Int) {
        switch karat {
        case 24: self = .k24
        case 23: self = .k23
        case 22: self = .k22
        case 20: self = .k20
        case 18: self = .k18
        case 14: self = .k14
        case 9: self = .k9
        default: return nil
        }
    }

    public init?(hallmark: String) {
        switch hallmark.trimmingCharacters(in: .whitespaces) {
        case "999", "24": self = .k24
        case "995": self = .k24_995
        case "958", "23": self = .k23
        case "916", "22": self = .k22
        case "833", "20": self = .k20
        case "750", "18": self = .k18
        case "585", "14": self = .k14
        case "375", "9": self = .k9
        default: return nil
        }
    }
}
