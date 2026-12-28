import UIKit
import JewelCore
import ValuationEngine
import GoldRateService
import PDFExporter
import PhotoStudio

enum ProofKind {
    /// For selling / exchanging.
    case proof
    /// A summary to show an insurer (not a certified valuation).
    case insurance
}

/// Turns locker items into the PDFExporter's input, with localised labels.
/// Reading the models happens on the main actor; decoding photos and drawing the PDF happen in the background.
enum ProofBuilder {
    /// Everything taken from one item, as plain values that can leave the main actor.
    private struct Row: Sendable {
        var item: ProofItem
        var photoData: Data?
        var billData: [Data]
    }

    @MainActor
    static func makePDF(kind: ProofKind, items: [JewelItem], rate24k: Double, deduction: Double,
                        snapshot: RateSnapshot) async throws -> URL {
        var total = 0.0
        let rows: [Row] = items.map { item in
            let value = item.value(rate24k: rate24k) ?? 0
            total += value
            let range = ValuationEngine.resaleRange(value: value, deductionPercent: deduction)
            var provenance: [String] = []
            if let date = item.purchaseDate { provenance.append(String(localized: "Bought \(Formatters.day(date))")) }
            if !item.jeweller.isEmpty { provenance.append(item.jeweller) }
            if !item.billNumber.isEmpty { provenance.append(String(localized: "Bill \(item.billNumber)")) }
            if !item.billCustomerName.isEmpty { provenance.append(String(localized: "In the name of \(item.billCustomerName)")) }
            if !item.huid.isEmpty { provenance.append(String(localized: "HUID \(item.huid)")) }
            if !item.stoneDetails.isEmpty { provenance.append(String(localized: "Stones: \(item.stoneDetails)")) }
            if provenance.isEmpty { provenance.append(String(localized: "No bill — inherited or gifted")) }

            var detail = "\(item.type.localizedName) · \(item.purity.longLabel) · \(String(localized: "\(WeightFormat.grams(item.netWeight)) net"))"
            if let gross = item.grossWeight { detail += " · " + String(localized: "\(WeightFormat.grams(gross)) gross") }

            let proof = ProofItem(
                name: item.name,
                detailLine: detail,
                provenanceLine: provenance.joined(separator: " · "),
                ownerLine: item.owner.map { String(localized: "Owner: \($0.name)") },
                valueToday: value,
                resaleLow: range.lowerBound,
                resaleHigh: range.upperBound,
                purchasePrice: item.purchasePrice,
                photoData: nil,
                billImageData: []
            )
            return Row(item: proof, photoData: item.cutoutData ?? item.photoData,
                       billData: item.sortedBillPages.map(\.imageData))
        }
        let totalRange = ValuationEngine.resaleRange(value: total, deductionPercent: deduction)

        let isInsurance = kind == .insurance
        let labels = ProofLabels(
            sectionLabel: isInsurance ? String(localized: "Insurance summary") : String(localized: "Proof of ownership"),
            title: isInsurance ? String(localized: "Jewellery summary for insurance") : String(localized: "Jewellery proof"),
            generatedLine: String(localized: "Prepared on \(Date.now.formatted(date: .long, time: .shortened)) · \(rows.count) pieces"),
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
        let stamp = Date.now.formatted(.iso8601.year().month().day())
        let name = isInsurance ? "\(Brand.appName) insurance summary \(stamp)" : "\(Brand.appName) proof \(stamp)"
        let input = RenderInput(rows: rows, total: total, low: totalRange.lowerBound, high: totalRange.upperBound,
                                labels: labels, theme: theme, fileName: name)
        return try await Task.detached(priority: .userInitiated) { try render(input) }.value
    }

    private struct RenderInput: Sendable {
        var rows: [Row]
        var total, low, high: Double
        var labels: ProofLabels
        var theme: PDFTheme
        var fileName: String
    }

    private nonisolated static func render(_ input: RenderInput) throws -> URL {
        // Decode small copies only, then let the exporter compress them (photo ≤ 600 px, bills ≤ 1800 px).
        let items = input.rows.map { row in
            let p = row.item
            return ProofItem(name: p.name, detailLine: p.detailLine, provenanceLine: p.provenanceLine,
                             ownerLine: p.ownerLine, valueToday: p.valueToday, resaleLow: p.resaleLow,
                             resaleHigh: p.resaleHigh, purchasePrice: p.purchasePrice,
                             photo: row.photoData.flatMap { ImageTools.thumbnail(from: $0, maxDimension: 600) },
                             billImages: row.billData.compactMap { ImageTools.thumbnail(from: $0, maxDimension: 1800) })
        }
        let data = PDFExporter.render(items: items, totalValue: input.total, resaleLow: input.low,
                                      resaleHigh: input.high, labels: input.labels, theme: input.theme)
        return try PDFExporter.writeTemporaryFile(data, fileName: input.fileName)
    }
}
