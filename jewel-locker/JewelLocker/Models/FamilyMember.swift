import Foundation
import SwiftData

extension SchemaV1 {
    /// Someone in the family the jewellery belongs to.
    @Model
    final class FamilyMember {
        var uuid: UUID = UUID()
        var name: String = ""
        var relationRaw: String = Relation.other.rawValue
        var sortOrder: Int = 0
        var createdAt: Date = Date()

        @Relationship(deleteRule: .nullify, inverse: \JewelItem.owner)
        var ownedItems: [JewelItem]?

        init(name: String, relation: Relation, sortOrder: Int) {
            self.name = name
            relationRaw = relation.rawValue
            self.sortOrder = sortOrder
        }
    }
}

extension FamilyMember {
    var items: [JewelItem] { ownedItems ?? [] }

    var relation: Relation {
        get { Relation(rawValue: relationRaw) ?? .other }
        set { relationRaw = newValue.rawValue }
    }
}

/// Who the jewellery belongs to. The display name is editable; the relation picks a sensible default.
enum Relation: String, CaseIterable, Identifiable, Codable {
    case me, mother, wife, husband, daughter, son, grandmother, motherInLaw, sister, daughterInLaw, other
    var id: String { rawValue }

    var defaultName: String {
        switch self {
        case .me: String(localized: "Me")
        case .mother: String(localized: "Mom")
        case .wife: String(localized: "Wife")
        case .husband: String(localized: "Husband")
        case .daughter: String(localized: "Daughter")
        case .son: String(localized: "Son")
        case .grandmother: String(localized: "Grandmother")
        case .motherInLaw: String(localized: "Mother-in-law")
        case .sister: String(localized: "Sister")
        case .daughterInLaw: String(localized: "Daughter-in-law")
        case .other: String(localized: "Family")
        }
    }
}
