import Foundation
import JewelCore
import ValuationEngine
import BillChecker

extension JewelItem {
    var valuationInput: ValuationInput {
        ValuationInput(netWeight: netWeight, purity: purity, purchasePrice: purchasePrice)
    }

    func value(rate24k: Double?) -> Double? {
        guard let rate24k else { return nil }
        return ValuationEngine.value(netWeight: netWeight, purity: purity, rate24k: rate24k)
    }

    var billFacts: BillFacts {
        BillFacts(
            itemType: type, purity: purity, grossWeight: grossWeight, stoneWeight: stoneWeight, netWeight: netWeight,
            billRatePerGram: billRatePerGram, goldValue: goldValue, makingCharges: makingCharges,
            makingPercent: makingPercent, wastageAmount: wastageAmount, wastagePercent: wastagePercent,
            stoneCharges: stoneCharges, gstAmount: gstAmount, totalAmount: purchasePrice,
            huid: huid.isEmpty ? nil : huid, billDate: purchaseDate, publishedRate: billStandardRate,
            billRateSource: billRateSource
        )
    }

    var billRateSource: RateProvenance? {
        get { billRateSourceRaw.flatMap(RateProvenance.init(rawValue:)) }
        set { billRateSourceRaw = newValue?.rawValue }
    }

    /// "24.5 g · 22K"
    var weightPurityLine: String {
        "\(WeightFormat.grams(netWeight)) · \(purity.label)"
    }
}

extension JewelleryType {
    var localizedName: String {
        switch self {
        case .necklace: String(localized: "Necklace")
        case .chain: String(localized: "Chain")
        case .mangalsutra: String(localized: "Mangalsutra")
        case .bangle: String(localized: "Bangles")
        case .bracelet: String(localized: "Bracelet")
        case .ring: String(localized: "Ring")
        case .earrings: String(localized: "Earrings")
        case .pendant: String(localized: "Pendant")
        case .anklet: String(localized: "Anklets")
        case .nosePin: String(localized: "Nose pin")
        case .coin: String(localized: "Coin / bar")
        case .other: String(localized: "Other")
        }
    }

    /// Line-art illustration used when there is no photo.
    var illustration: Illustration {
        switch self {
        case .necklace, .mangalsutra, .chain, .pendant: .necklace
        case .bangle, .bracelet, .anklet: .bangles
        case .ring, .earrings, .nosePin: .ringBox
        case .coin, .other: .ringBox
        }
    }
}

extension Purity {
    /// "22K (916)"
    var longLabel: String { "\(label) (\(hallmarkCode))" }
}
