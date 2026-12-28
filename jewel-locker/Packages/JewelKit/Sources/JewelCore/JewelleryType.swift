import Foundation

public enum JewelleryType: String, CaseIterable, Codable, Sendable, Identifiable, Hashable {
    case necklace, chain, mangalsutra, bangle, bracelet, ring, earrings, pendant, anklet, nosePin, coin, other

    public var id: String { rawValue }

    /// Words (English + common Hindi/Gujarati transliterations) that appear on bills.
    public var billKeywords: [String] {
        switch self {
        case .necklace: return ["necklace", "neckless", "haar", "har", "rani haar", "choker"]
        case .chain: return ["chain", "chen"]
        case .mangalsutra: return ["mangalsutra", "mangal sutra", "mangalsutr"]
        case .bangle: return ["bangle", "bangles", "kada", "kangan", "bangdi"]
        case .bracelet: return ["bracelet", "brace let", "lucky"]
        case .ring: return ["ring", "anguthi", "angoothi", "vinti", "veti"]
        case .earrings: return ["earring", "earrings", "ear ring", "jhumka", "jhumki", "tops", "bali", "kundal", "studs"]
        case .pendant: return ["pendant", "locket", "pendent"]
        case .anklet: return ["anklet", "payal", "pajeb", "jhanjhar"]
        case .nosePin: return ["nose pin", "nosepin", "nath", "nathni", "laung"]
        case .coin: return ["coin", "biscuit", "gold bar", "sikka"]
        case .other: return []
        }
    }

    /// Order in which keywords are tested — more specific words first
    /// (e.g. "earring" must win over "ring", "mangalsutra" over "chain").
    public static let matchOrder: [JewelleryType] = [
        .mangalsutra, .earrings, .nosePin, .necklace, .pendant, .bracelet, .bangle, .anklet, .coin, .chain, .ring,
    ]
}
