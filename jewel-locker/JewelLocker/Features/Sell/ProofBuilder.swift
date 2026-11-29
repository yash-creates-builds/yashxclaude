import UIKit
import JewelCore
import ValuationEngine
import GoldRateService
import PDFExporter

enum ProofKind {
    /// For selling / exchanging.
    case proof
    /// "Insurance valuation report" (Locker Plus).
    case insurance
}

/// Turns locker items into the PDFExporter's input, with localised labels.
enum ProofBuilder {
    @MainActor
    static func makePDF(kind: ProofKind, items: [JewelItem], rate24k: Double, deduction: Double,
                        snapshot: RateSnapshot) throws -> URL {
        var total = 0.0
        let proofItems: [ProofItem] = items.map { item in
            let value = item.value(rate24k: rate24k) ?? 0
            total += value
            let range = ValuationEngine.resaleRange(value: value, deductionPercent: deduction)
            var provenance: [String] = []
            if let date = item.purchaseDate { provenance.append(String(localized: "Bought \(Formatters.day(date))")) }
            if !item.jeweller.isEmpty { provenance.append(item.jeweller) }
            if !item.billNumber.isEmpty { provenance.append(String(localized: "Bill \(item.billNumber)")) }
            if !item.billCustomerName.isEmpty { provenance.append(String(localized: "In the name of \(item.billCustomerName)")) }
            if !item.huid.isEmpty { provenance.append("HUID \(item.huid)") }
            if !item.stoneDetails.isEmpty { provenance.append(String(localized: "Stones: \(item.stoneDetails)")) }
            if provenance.isEmpty { provenance.append(String(localized: "No bill — inherited or gifted")) }

            var detail = "\(item.type.localizedName) · \(item.purity.longLabel) · \(String(localized: "\(WeightFormat.grams(item.netWeight)) net"))"
            if let gross = item.grossWeight { detail += " · " + String(localized: "\(WeightFormat.grams(gross)) gross") }

            return ProofItem(
                name: item.name,
                detailLine: detail,
                provenanceLine: provenance.joined(separator: " · "),
                ownerLine: item.owner.map { String(localized: "Owner: \($0.name)") },
                valueToday: value,
                resaleLow: range.lowerBound,
                resaleHigh: range.upperBound,
                purchasePrice: item.purchasePrice,
                photo: item.cutoutImage(maxDimension: 500) ?? item.photoImage(maxDimension: 500),
                billImages: item.sortedBillPages.compactMap { $0.image(maxDimension: 1800) }
            )
        }
        let totalRange = ValuationEngine.resaleRange(value: total, deductionPercent: deduction)

        let isInsurance = kind == .insurance
        let labels = ProofLabels(
            sectionLabel: isInsurance ? String(localized: "Valuation report") : String(localized: "Proof of ownership"),
            title: isInsurance ? String(localized: "Jewellery valuation for insurance") : String(localized: "Jewellery proof"),
            generatedLine: String(localized: "Prepared on \(Date.now.formatted(date: .long, time: .shortened)) · \(proofItems.count) pieces"),
            rateLine: String(localized: "Gold rate used: \(Formatters.rateLineForPDF(snapshot))"),
            totalValueLabel: String(localized: "Gold value today"),
            resaleLabel: String(localized: "Likely resale"),
            paidLabel: String(localized: "Paid"),
            billsSectionTitle: String(localized: "Original bill"),
            billCaption: { name in String(localized: "Bill for \(name)") },
            disclaimer: isInsurance
                ? String(localized: "Estimated gold value only (net weight × purity × 24K rate). Stones, diamonds and making charges are not valued. For a certified valuation, consult a registered valuer.")
                : String(localized: "Estimated gold value only (net weight × purity × 24K rate). Stones are not valued. Resale range assumes the jeweller's deduction shown. Not a certified valuation."),
            pageLabel: { page in String(localized: "Page \(page)") }
        )
        let theme = PDFTheme(
            accent: PDFTheme.catalogue.accent, ink: PDFTheme.catalogue.ink, secondaryInk: PDFTheme.catalogue.secondaryInk,
            hairline: PDFTheme.catalogue.hairline, tile: PDFTheme.catalogue.tile,
            serifName: JLFont.pdfSerifName(italic: false), serifItalicName: JLFont.pdfSerifName(italic: true)
        )
        let data = PDFExporter.render(items: proofItems, totalValue: total, resaleLow: totalRange.lowerBound,
                                      resaleHigh: totalRange.upperBound, labels: labels, theme: theme)
        let stamp = Date.now.formatted(.iso8601.year().month().day())
        let name = isInsurance ? "\(Brand.appName) valuation \(stamp)" : "\(Brand.appName) proof \(stamp)"
        return try PDFExporter.writeTemporaryFile(data, fileName: name)
    }
}
