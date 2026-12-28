import Foundation
import SwiftData
import JewelCore

extension SchemaV1 {
    /// One piece of jewellery.
    @Model
    final class JewelItem {
        var uuid: UUID = UUID()
        var name: String = ""
        var typeRaw: String = JewelleryType.other.rawValue
        var purityRaw: String = Purity.k22.rawValue
        var grossWeight: Double?
        var netWeight: Double = 0
        var stoneWeight: Double?
        /// Diamonds / stones are described, never valued.
        var stoneDetails: String = ""
        var owner: FamilyMember?

        var hasBill: Bool = false
        var purchaseDate: Date?
        /// Bill total — what the family paid.
        var purchasePrice: Double?
        var jeweller: String = ""
        var billNumber: String = ""
        var huid: String = ""
        var billRatePerGram: Double?
        /// Where `billRatePerGram` came from (RateProvenance raw value). Lets the bill check tell a rate
        /// printed on the item apart from one copied from the shop's board-rate line.
        var billRateSourceRaw: String?
        var goldValue: Double?
        var makingCharges: Double?
        var makingPercent: Double?
        var wastageAmount: Double?
        var wastagePercent: Double?
        var stoneCharges: Double?
        var gstAmount: Double?
        /// The shop's own rate for this purity printed on the bill ("Standard Rate…"), per gram.
        var billStandardRate: Double?
        /// Name the bill is made out to (kept as proof for selling / insurance).
        var billCustomerName: String = ""
        /// Number of "ask your jeweller" points from the last bill check (nil = never checked).
        var lastCheckAskCount: Int?

        var notes: String = ""
        /// Original photo, kept as-is.
        @Attribute(.externalStorage) var photoData: Data?
        /// Vision cut-out (PNG with transparency) shown on the light-blue studio tile.
        @Attribute(.externalStorage) var cutoutData: Data?

        @Relationship(deleteRule: .cascade, inverse: \BillPage.item)
        var pages: [BillPage]?

        var createdAt: Date = Date()
        var updatedAt: Date = Date()

        init(name: String, type: JewelleryType, purity: Purity, netWeight: Double) {
            self.name = name
            typeRaw = type.rawValue
            purityRaw = purity.rawValue
            self.netWeight = netWeight
        }
    }
}

extension JewelItem {
    var type: JewelleryType {
        get { JewelleryType(rawValue: typeRaw) ?? .other }
        set { typeRaw = newValue.rawValue }
    }

    var purity: Purity {
        get { Purity(rawValue: purityRaw) ?? .k22 }
        set { purityRaw = newValue.rawValue }
    }

    /// Bill pages (never nil for callers).
    var billPages: [BillPage] {
        get { pages ?? [] }
        set { pages = newValue }
    }

    var sortedBillPages: [BillPage] { billPages.sorted { $0.order < $1.order } }

    /// Stable 0…3 index so each item keeps the same tile colour.
    var tileIndex: Int { Int(uuid.uuid.0) % 4 }
}
