import UIKit
import JewelCore
import BillParser

/// Editable copy of an item used by the add / edit form. Numbers are kept as text while typing.
struct ItemDraft {
    var name = ""
    var type: JewelleryType = .necklace
    var purity: Purity = .k22
    var grossWeight = ""
    var netWeight = ""
    var stoneWeight = ""
    var stoneDetails = ""
    var owner: FamilyMember?

    var hasBill = false
    var hasPurchaseDate = false
    var purchaseDate = Date.now
    var purchasePrice = ""
    var jeweller = ""
    var billNumber = ""
    var huid = ""
    var ratePerGram = ""
    /// Where the rate came from, and the text it had then — if the person changes it, it becomes "typed by you".
    var rateSource: RateProvenance?
    private var rateTextAtLoad = ""
    var goldValue = ""
    var makingCharges = ""
    var makingPercent = ""
    var wastageAmount = ""
    var wastagePercent = ""
    var stoneCharges = ""
    var gstAmount = ""
    var notes = ""
    /// Rates printed on the scanned bill, per purity (kept so a purity change picks the right one).
    var billRates: [Purity: Double] = [:]
    /// Name printed on the bill ("Customer Name : …").
    var billCustomerName = ""
    /// A family member to create on save, when the bill's name doesn't match anyone yet.
    var newOwnerName: String?

    /// New images picked in this session (nil = keep what the item already has).
    var newPhoto: UIImage?
    var newCutout: UIImage?
    var newBillImages: [UIImage] = []
    /// Saved bill pages the person removed while editing.
    var removedPageIDs: Set<UUID> = []
    /// The person removed the saved photo while editing.
    var removePhoto = false

    /// Which fields came from the scan — shown with a small "read from bill" mark.
    var scannedFields: Set<String> = []

    init() {}

    init(parsed: ParsedBill, billImages: [UIImage]) {
        hasBill = true
        newBillImages = billImages
        if let t = parsed.itemType { type = t; scannedFields.insert("type") }
        if let p = parsed.purity { purity = p; scannedFields.insert("purity") }
        name = parsed.itemDescription.flatMap { $0.count >= 3 ? $0 : nil } ?? ""
        let numbers: [(Double?, WritableKeyPath<ItemDraft, String>, String)] = [
            (parsed.grossWeight, \.grossWeight, "gross"),
            (parsed.netWeight, \.netWeight, "net"),
            (parsed.stoneWeight, \.stoneWeight, "stone"),
            (parsed.totalAmount, \.purchasePrice, "price"),
            (parsed.ratePerGram, \.ratePerGram, "rate"),
            (parsed.goldValue, \.goldValue, "goldValue"),
            (parsed.makingCharges, \.makingCharges, "making"),
            (parsed.makingPercent, \.makingPercent, "makingPercent"),
            (parsed.wastageAmount, \.wastageAmount, "wastage"),
            (parsed.wastagePercent, \.wastagePercent, "wastagePercent"),
            (parsed.stoneCharges, \.stoneCharges, "stoneCharges"),
            (parsed.gstAmount, \.gstAmount, "gst"),
        ]
        for (value, path, key) in numbers {
            guard let value else { continue }
            self[keyPath: path] = Self.text(value)
            scannedFields.insert(key)
        }
        // Weights are shown the way bills print them: 1.050
        grossWeight = Self.weightText(parsed.grossWeight)
        netWeight = Self.weightText(parsed.netWeight)
        stoneWeight = Self.weightText(parsed.stoneWeight)
        if let date = parsed.billDate { purchaseDate = date; hasPurchaseDate = true; scannedFields.insert("date") }
        if let j = parsed.jewellerName { jeweller = j; scannedFields.insert("jeweller") }
        if let b = parsed.billNumber { billNumber = b; scannedFields.insert("billNumber") }
        if let h = parsed.huid { huid = h; scannedFields.insert("huid") }
        billRates = parsed.billRates
        rateSource = parsed.ratePerGramSource
        rateTextAtLoad = ratePerGram
        if let customer = parsed.customerName { billCustomerName = customer; scannedFields.insert("customer") }
    }

    init(item: JewelItem) {
        name = item.name
        type = item.type
        purity = item.purity
        grossWeight = Self.weightText(item.grossWeight)
        netWeight = Self.weightText(item.netWeight)
        stoneWeight = Self.weightText(item.stoneWeight)
        stoneDetails = item.stoneDetails
        owner = item.owner
        hasBill = item.hasBill
        hasPurchaseDate = item.purchaseDate != nil
        purchaseDate = item.purchaseDate ?? .now
        purchasePrice = Self.text(item.purchasePrice)
        jeweller = item.jeweller
        billNumber = item.billNumber
        huid = item.huid
        ratePerGram = Self.text(item.billRatePerGram)
        rateSource = item.billRateSource
        rateTextAtLoad = ratePerGram
        goldValue = Self.text(item.goldValue)
        makingCharges = Self.text(item.makingCharges)
        makingPercent = Self.text(item.makingPercent)
        wastageAmount = Self.text(item.wastageAmount)
        wastagePercent = Self.text(item.wastagePercent)
        stoneCharges = Self.text(item.stoneCharges)
        gstAmount = Self.text(item.gstAmount)
        notes = item.notes
        billCustomerName = item.billCustomerName
    }

    // MARK: - Change tracking

    /// Everything the bill check looks at. If it changes, the old check result no longer applies.
    var billFingerprint: String {
        [purity.rawValue, type.rawValue, netWeight, grossWeight, stoneWeight, purchasePrice, ratePerGram, goldValue,
         makingCharges, makingPercent, wastageAmount, wastagePercent, stoneCharges, gstAmount, huid,
         hasPurchaseDate ? "\(purchaseDate.timeIntervalSince1970)" : "-", "\(newBillImages.count)", "\(removedPageIDs.count)"]
            .joined(separator: "|")
    }

    /// Everything the person can type or pick — used to ask "Discard changes?" before closing.
    var fingerprint: String {
        [billFingerprint, name, stoneDetails, notes, jeweller, billNumber, billCustomerName,
         owner?.uuid.uuidString ?? "-", newOwnerName ?? "-", "\(hasBill)", newPhoto == nil ? "" : "photo", "\(removePhoto)"]
            .joined(separator: "|")
    }

    // MARK: - Validation

    var netWeightValue: Double? { NumberParsing.double(from: netWeight).flatMap { $0 > 0 ? $0 : nil } }
    var canSave: Bool { netWeightValue != nil }

    var displayName: String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? type.localizedName : trimmed
    }

    // MARK: - Apply

    func apply(to item: JewelItem) {
        item.name = displayName
        item.type = type
        item.purity = purity
        item.netWeight = netWeightValue ?? item.netWeight
        item.grossWeight = Self.number(grossWeight)
        item.stoneWeight = Self.number(stoneWeight)
        item.stoneDetails = stoneDetails
        item.owner = owner
        item.hasBill = hasBill || !newBillImages.isEmpty || !item.billPages.isEmpty
        item.purchaseDate = hasPurchaseDate ? purchaseDate : nil
        item.purchasePrice = Self.number(purchasePrice)
        item.jeweller = jeweller.trimmingCharacters(in: .whitespaces)
        item.billNumber = billNumber.trimmingCharacters(in: .whitespaces)
        item.huid = huid.trimmingCharacters(in: .whitespaces).uppercased()
        item.billRatePerGram = Self.number(ratePerGram)
        if item.billRatePerGram == nil {
            item.billRateSource = nil
        } else if ratePerGram != rateTextAtLoad || rateSource == nil {
            item.billRateSource = .userEntered
        } else {
            item.billRateSource = rateSource
        }
        item.goldValue = Self.number(goldValue)
        item.makingCharges = Self.number(makingCharges)
        item.makingPercent = Self.number(makingPercent)
        item.wastageAmount = Self.number(wastageAmount)
        item.wastagePercent = Self.number(wastagePercent)
        item.stoneCharges = Self.number(stoneCharges)
        item.gstAmount = Self.number(gstAmount)
        if !billRates.isEmpty { item.billStandardRate = billRates[purity] }
        item.notes = notes
        item.billCustomerName = billCustomerName.trimmingCharacters(in: .whitespaces)
        item.updatedAt = .now
    }

    static func number(_ text: String) -> Double? { NumberParsing.double(from: text) }

    static func weightText(_ value: Double?) -> String {
        value.map(WeightFormat.threeDecimals) ?? ""
    }

    static func text(_ value: Double?) -> String {
        guard let value else { return "" }
        if value == value.rounded() { return String(Int64(value)) }
        var s = String(format: "%.3f", value)
        while s.hasSuffix("0") { s.removeLast() }
        if s.hasSuffix(".") { s.removeLast() }
        return s
    }
}
