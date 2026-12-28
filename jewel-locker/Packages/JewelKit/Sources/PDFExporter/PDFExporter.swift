#if os(iOS)
import UIKit
import JewelCore

/// One line in the proof document. All text arrives already localised from the app.
///
/// Images are stored as compressed `Data` (not `UIImage`), so a `ProofItem` is `Sendable` and the PDF can be
/// rendered off the main thread without holding full-size bitmaps in memory.
public struct ProofItem: Sendable {
    public var name: String
    /// e.g. "Necklace · 22K · 24.35 g net"
    public var detailLine: String
    /// e.g. "Bought 12 Mar 2021 · Shree Ganesh Jewellers · HUID AB12CD"
    public var provenanceLine: String
    public var ownerLine: String?
    public var valueToday: Double
    public var resaleLow: Double
    public var resaleHigh: Double
    public var purchasePrice: Double?
    /// JPEG or PNG data (PNG keeps a cut-out's transparency).
    public var photoData: Data?
    /// JPEG data of each bill page.
    public var billImageData: [Data]

    public init(name: String, detailLine: String, provenanceLine: String, ownerLine: String?, valueToday: Double,
                resaleLow: Double, resaleHigh: Double, purchasePrice: Double?, photoData: Data?, billImageData: [Data]) {
        self.name = name
        self.detailLine = detailLine
        self.provenanceLine = provenanceLine
        self.ownerLine = ownerLine
        self.valueToday = valueToday
        self.resaleLow = resaleLow
        self.resaleHigh = resaleHigh
        self.purchasePrice = purchasePrice
        self.photoData = photoData
        self.billImageData = billImageData
    }

    /// Convenience (source-compatible) initialiser: downsamples and compresses the images right away —
    /// photo to ≤ 600 px, bills to ≤ 1800 px JPEG at 0.7.
    public init(name: String, detailLine: String, provenanceLine: String, ownerLine: String?, valueToday: Double,
                resaleLow: Double, resaleHigh: Double, purchasePrice: Double?, photo: UIImage?, billImages: [UIImage]) {
        self.init(name: name, detailLine: detailLine, provenanceLine: provenanceLine, ownerLine: ownerLine,
                  valueToday: valueToday, resaleLow: resaleLow, resaleHigh: resaleHigh, purchasePrice: purchasePrice,
                  photoData: photo.flatMap { PDFImages.encode($0, maxPixels: 600, quality: 0.8) },
                  billImageData: billImages.compactMap { PDFImages.encode($0, maxPixels: 1800, quality: 0.7, forceJPEG: true) })
    }
}

/// Image downsampling / compression for the PDF. UIGraphicsImageRenderer is thread-safe.
enum PDFImages {
    static func encode(_ image: UIImage, maxPixels: CGFloat, quality: CGFloat, forceJPEG: Bool = false) -> Data? {
        let pixelWidth = image.size.width * image.scale
        let pixelHeight = image.size.height * image.scale
        let longest = max(pixelWidth, pixelHeight)
        guard longest > 0 else { return nil }
        let factor = min(1, maxPixels / longest)
        let target = CGSize(width: max(1, (pixelWidth * factor).rounded()), height: max(1, (pixelHeight * factor).rounded()))
        let hasAlpha: Bool = {
            guard !forceJPEG, let alpha = image.cgImage?.alphaInfo else { return false }
            return ![CGImageAlphaInfo.none, .noneSkipFirst, .noneSkipLast].contains(alpha)
        }()
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = !hasAlpha
        let resized = UIGraphicsImageRenderer(size: target, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
        return hasAlpha ? resized.pngData() : resized.jpegData(compressionQuality: quality)
    }
}

/// Localised labels used inside the PDF.
public struct ProofLabels: Sendable {
    public var sectionLabel: String      // "PROOF OF OWNERSHIP" / "VALUATION REPORT"
    public var title: String             // "Jewellery proof"
    public var generatedLine: String     // "Prepared on 28 Nov 2026"
    public var rateLine: String          // "Gold rate used: 24K ₹7,650/g (live, 2h ago)"
    public var totalValueLabel: String   // "Gold value today"
    public var resaleLabel: String       // "Likely resale"
    public var paidLabel: String         // "Paid"
    public var billsSectionTitle: String // "Original bills"
    public var billCaption: @Sendable (String) -> String // item name → "Bill for Rani haar"
    public var disclaimer: String
    public var pageLabel: @Sendable (Int) -> String

    public init(sectionLabel: String, title: String, generatedLine: String, rateLine: String,
                totalValueLabel: String, resaleLabel: String, paidLabel: String, billsSectionTitle: String,
                billCaption: @escaping @Sendable (String) -> String, disclaimer: String,
                pageLabel: @escaping @Sendable (Int) -> String) {
        self.sectionLabel = sectionLabel
        self.title = title
        self.generatedLine = generatedLine
        self.rateLine = rateLine
        self.totalValueLabel = totalValueLabel
        self.resaleLabel = resaleLabel
        self.paidLabel = paidLabel
        self.billsSectionTitle = billsSectionTitle
        self.billCaption = billCaption
        self.disclaimer = disclaimer
        self.pageLabel = pageLabel
    }
}

/// UIColor is immutable and thread-safe, so the theme can cross threads.
public struct PDFTheme: @unchecked Sendable {
    public var accent: UIColor
    public var ink: UIColor
    public var secondaryInk: UIColor
    public var hairline: UIColor
    public var tile: UIColor
    public var serifName: String
    public var serifItalicName: String

    public init(accent: UIColor, ink: UIColor, secondaryInk: UIColor, hairline: UIColor, tile: UIColor,
                serifName: String = "Lora-Regular", serifItalicName: String = "Lora-Italic") {
        self.accent = accent
        self.ink = ink
        self.secondaryInk = secondaryInk
        self.hairline = hairline
        self.tile = tile
        self.serifName = serifName
        self.serifItalicName = serifItalicName
    }

    /// Print colours are always the light palette, whatever the phone's appearance.
    public static let catalogue = PDFTheme(
        accent: UIColor(red: 0xC8 / 255, green: 0x10 / 255, blue: 0x2E / 255, alpha: 1),
        ink: UIColor(red: 0x2B / 255, green: 0x25 / 255, blue: 0x22 / 255, alpha: 1),
        secondaryInk: UIColor(red: 0x2B / 255, green: 0x25 / 255, blue: 0x22 / 255, alpha: 0.62),
        hairline: UIColor(red: 0xB8 / 255, green: 0x97 / 255, blue: 0x5A / 255, alpha: 1),
        tile: UIColor(red: 0xEE / 255, green: 0xF7 / 255, blue: 0xFA / 255, alpha: 1)
    )
}

/// Renders the "proof" / "insurance valuation" PDF: catalogue-style header, a Sindoor statement block
/// with the total, one row per item, then each original bill on its own page.
///
/// Uses only thread-safe drawing APIs (UIGraphicsPDFRenderer, NSAttributedString drawing, UIBezierPath, UIImage
/// from Data), so `render` can and should be called from a background task, e.g. `Task.detached { render(…) }`.
public enum PDFExporter {
    static let pageSize = CGSize(width: 595.2, height: 841.8) // A4 in points
    static let margin: CGFloat = 48

    public static func render(items: [ProofItem], totalValue: Double, resaleLow: Double, resaleHigh: Double,
                              labels: ProofLabels, theme: PDFTheme = .catalogue) -> Data {
        let format = UIGraphicsPDFRendererFormat()
        format.documentInfo = [
            kCGPDFContextTitle as String: labels.title,
            kCGPDFContextCreator as String: Brand.appName,
        ]
        let renderer = UIGraphicsPDFRenderer(bounds: CGRect(origin: .zero, size: pageSize), format: format)
        return renderer.pdfData { context in
            var page = 1
            var y: CGFloat = 0

            func newPage() {
                context.beginPage()
                y = margin
                drawFooter(page: page, labels: labels, theme: theme)
                page += 1
            }

            newPage()
            y = drawHeader(at: y, labels: labels, theme: theme)
            y = drawStatement(at: y + 16, total: totalValue, low: resaleLow, high: resaleHigh, labels: labels, theme: theme)
            y += 24

            let rowHeight: CGFloat = 112
            for item in items {
                if y + rowHeight > pageSize.height - margin - 40 { newPage() }
                drawItemRow(item, at: y, height: rowHeight, labels: labels, theme: theme)
                y += rowHeight
            }

            let bills = items.flatMap { item in item.billImageData.map { (item.name, $0) } }
            for (name, data) in bills {
                guard let image = UIImage(data: data) else { continue }
                newPage()
                y = drawSectionLabel(labels.billsSectionTitle.uppercased(), at: y, theme: theme)
                let caption = labels.billCaption(name)
                y = draw(caption, font: serif(theme.serifName, 22), color: theme.ink,
                         in: CGRect(x: margin, y: y + 6, width: contentWidth, height: 30)) + 12
                drawBill(image, in: CGRect(x: margin, y: y, width: contentWidth, height: pageSize.height - y - margin - 48), theme: theme)
            }
        }
    }

    public static func writeTemporaryFile(_ data: Data, fileName: String) throws -> URL {
        let safe = fileName.replacingOccurrences(of: "/", with: "-")
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(safe).appendingPathExtension("pdf")
        try data.write(to: url, options: [.atomic, .completeFileProtection])
        return url
    }

    // MARK: - Pieces

    static var contentWidth: CGFloat { pageSize.width - margin * 2 }

    static func serif(_ name: String, _ size: CGFloat) -> UIFont {
        UIFont(name: name, size: size) ?? {
            let base = UIFont.systemFont(ofSize: size)
            if let descriptor = base.fontDescriptor.withDesign(.serif) { return UIFont(descriptor: descriptor, size: size) }
            return base
        }()
    }

    static func sans(_ size: CGFloat, weight: UIFont.Weight = .regular) -> UIFont {
        UIFont.systemFont(ofSize: size, weight: weight)
    }

    @discardableResult
    static func draw(_ text: String, font: UIFont, color: UIColor, in rect: CGRect,
                     alignment: NSTextAlignment = .left, kern: CGFloat = 0) -> CGFloat {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = alignment
        paragraph.lineBreakMode = .byWordWrapping
        let options: NSStringDrawingOptions = [.usesLineFragmentOrigin, .usesFontLeading, .truncatesLastVisibleLine]
        let attributes: [NSAttributedString.Key: Any] = [
            .font: font, .foregroundColor: color, .paragraphStyle: paragraph, .kern: kern,
        ]
        let string = NSAttributedString(string: text, attributes: attributes)
        // Text that doesn't fit its box is cut with "…" on the last visible line instead of overflowing.
        let bounds = string.boundingRect(with: CGSize(width: rect.width, height: rect.height),
                                         options: options, context: nil)
        string.draw(with: rect, options: options, context: nil)
        return rect.minY + min(ceil(bounds.height), rect.height)
    }

    static func hairline(y: CGFloat, color: UIColor, width: CGFloat = 0.5, from x: CGFloat = margin, to endX: CGFloat? = nil) {
        let path = UIBezierPath()
        path.move(to: CGPoint(x: x, y: y))
        path.addLine(to: CGPoint(x: endX ?? pageSize.width - margin, y: y))
        path.lineWidth = width
        color.setStroke()
        path.stroke()
    }

    static func drawSectionLabel(_ text: String, at y: CGFloat, theme: PDFTheme) -> CGFloat {
        let bottom = draw(text, font: serif(theme.serifItalicName, 11), color: theme.accent,
                          in: CGRect(x: margin, y: y, width: contentWidth, height: 16), kern: 2)
        hairline(y: bottom + 4, color: theme.accent)
        return bottom + 10
    }

    static func drawHeader(at y: CGFloat, labels: ProofLabels, theme: PDFTheme) -> CGFloat {
        draw(Brand.appName.uppercased(), font: sans(8, weight: .medium), color: theme.secondaryInk,
             in: CGRect(x: margin, y: y, width: contentWidth, height: 12), alignment: .right, kern: 2)
        var cursor = drawSectionLabel(labels.sectionLabel.uppercased(), at: y + 14, theme: theme)
        cursor = draw(labels.title, font: serif(theme.serifName, 34), color: theme.ink,
                      in: CGRect(x: margin, y: cursor + 4, width: contentWidth, height: 80))
        cursor = draw(labels.generatedLine, font: sans(10), color: theme.secondaryInk,
                      in: CGRect(x: margin, y: cursor + 6, width: contentWidth, height: 16))
        cursor = draw(labels.rateLine, font: sans(10), color: theme.secondaryInk,
                      in: CGRect(x: margin, y: cursor + 2, width: contentWidth, height: 30))
        return cursor
    }

    static func drawStatement(at y: CGFloat, total: Double, low: Double, high: Double,
                              labels: ProofLabels, theme: PDFTheme) -> CGFloat {
        let rect = CGRect(x: margin, y: y, width: contentWidth, height: 104)
        theme.accent.setFill()
        UIBezierPath(roundedRect: rect, cornerRadius: 4).fill()
        let inner = rect.insetBy(dx: 20, dy: 16)
        draw(labels.totalValueLabel.uppercased(), font: sans(9, weight: .medium), color: UIColor.white.withAlphaComponent(0.85),
             in: CGRect(x: inner.minX, y: inner.minY, width: inner.width, height: 14), kern: 1.5)
        draw(IndianMoney.full(total), font: serif(theme.serifName, 38), color: .white,
             in: CGRect(x: inner.minX, y: inner.minY + 14, width: inner.width, height: 46))
        let resale = "\(labels.resaleLabel): \(IndianMoney.full(low)) – \(IndianMoney.full(high))"
        draw(resale, font: sans(10), color: UIColor.white.withAlphaComponent(0.9),
             in: CGRect(x: inner.minX, y: inner.maxY - 14, width: inner.width, height: 14))
        return rect.maxY
    }

    static func drawItemRow(_ item: ProofItem, at y: CGFloat, height: CGFloat, labels: ProofLabels, theme: PDFTheme) {
        let tile = CGRect(x: margin, y: y + 12, width: 84, height: 84)
        theme.tile.setFill()
        UIBezierPath(roundedRect: tile, cornerRadius: 2).fill()
        if let data = item.photoData, let photo = UIImage(data: data) {
            let fitted = aspectFit(photo.size, in: tile.insetBy(dx: 6, dy: 6))
            photo.draw(in: fitted)
        }
        let textX = tile.maxX + 16
        let valueWidth: CGFloat = 150
        let textWidth = pageSize.width - margin - textX - valueWidth - 8
        var cursor = draw(item.name, font: serif(theme.serifName, 19), color: theme.ink,
                          in: CGRect(x: textX, y: y + 12, width: textWidth, height: 26))
        cursor = draw(item.detailLine, font: sans(9.5), color: theme.ink,
                      in: CGRect(x: textX, y: cursor + 2, width: textWidth, height: 28))
        if let owner = item.ownerLine {
            cursor = draw(owner, font: sans(9.5), color: theme.secondaryInk,
                          in: CGRect(x: textX, y: cursor + 2, width: textWidth, height: 14))
        }
        draw(item.provenanceLine, font: sans(8.5), color: theme.secondaryInk,
             in: CGRect(x: textX, y: cursor + 2, width: textWidth, height: 30))

        let valueX = pageSize.width - margin - valueWidth
        draw(IndianMoney.full(item.valueToday), font: serif(theme.serifName, 19), color: theme.accent,
             in: CGRect(x: valueX, y: y + 12, width: valueWidth, height: 24), alignment: .right)
        draw("\(labels.resaleLabel) \(IndianMoney.compact(item.resaleLow))–\(IndianMoney.compact(item.resaleHigh))",
             font: sans(8.5), color: theme.secondaryInk,
             in: CGRect(x: valueX, y: y + 38, width: valueWidth, height: 14), alignment: .right)
        if let paid = item.purchasePrice {
            draw("\(labels.paidLabel) \(IndianMoney.full(paid))", font: sans(8.5), color: theme.secondaryInk,
                 in: CGRect(x: valueX, y: y + 52, width: valueWidth, height: 14), alignment: .right)
        }
        hairline(y: y + height - 0.5, color: theme.hairline)
    }

    /// The bill is reproduced straight and unaltered (it's evidence), on a white card with a hairline border.
    static func drawBill(_ image: UIImage, in area: CGRect, theme: PDFTheme) {
        let card = aspectFit(image.size, in: area.insetBy(dx: 12, dy: 12))
        UIColor.white.setFill()
        UIBezierPath(rect: card.insetBy(dx: -8, dy: -8)).fill()
        image.draw(in: card)
        let border = UIBezierPath(rect: card.insetBy(dx: -8, dy: -8))
        border.lineWidth = 0.75
        theme.hairline.setStroke()
        border.stroke()
    }

    static func drawFooter(page: Int, labels: ProofLabels, theme: PDFTheme) {
        let y = pageSize.height - margin + 8
        hairline(y: y - 6, color: theme.hairline)
        draw(labels.disclaimer, font: sans(7.5), color: theme.secondaryInk,
             in: CGRect(x: margin, y: y, width: contentWidth - 60, height: 30))
        draw(labels.pageLabel(page), font: sans(7.5), color: theme.secondaryInk,
             in: CGRect(x: pageSize.width - margin - 60, y: y, width: 60, height: 12), alignment: .right)
    }

    static func aspectFit(_ size: CGSize, in rect: CGRect) -> CGRect {
        guard size.width > 0, size.height > 0 else { return rect }
        let scale = min(rect.width / size.width, rect.height / size.height)
        let w = size.width * scale
        let h = size.height * scale
        return CGRect(x: rect.midX - w / 2, y: rect.midY - h / 2, width: w, height: h)
    }
}
#endif
