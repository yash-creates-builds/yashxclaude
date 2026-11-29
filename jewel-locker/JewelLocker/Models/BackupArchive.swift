import Foundation
import SwiftData

/// Plain Codable copy of the whole locker, encrypted into a `.jlbackup` file.
struct BackupArchive: Codable {
    static let currentVersion = 1

    var version = BackupArchive.currentVersion
    var createdAt = Date()
    var members: [Member]
    var items: [Item]

    struct Member: Codable {
        var uuid: UUID
        var name: String
        var relation: String
        var sortOrder: Int
    }

    struct Item: Codable {
        var uuid: UUID
        var name: String
        var type: String
        var purity: String
        var grossWeight: Double?
        var netWeight: Double
        var stoneWeight: Double?
        var stoneDetails: String
        var ownerID: UUID?
        var hasBill: Bool
        var purchaseDate: Date?
        var purchasePrice: Double?
        var jeweller: String
        var billNumber: String
        var huid: String
        var billRatePerGram: Double?
        var goldValue: Double?
        var makingCharges: Double?
        var makingPercent: Double?
        var wastageAmount: Double?
        var wastagePercent: Double?
        var stoneCharges: Double?
        var gstAmount: Double?
        var billStandardRate: Double?
        var billCustomerName: String?
        var notes: String
        var photo: Data?
        var cutout: Data?
        var billPages: [Data]
        var createdAt: Date
    }
}

extension BackupArchive {
    @MainActor
    static func make(from context: ModelContext) throws -> BackupArchive {
        let members = try context.fetch(FetchDescriptor<FamilyMember>())
        let items = try context.fetch(FetchDescriptor<JewelItem>())
        return BackupArchive(
            members: members.map { Member(uuid: $0.uuid, name: $0.name, relation: $0.relationRaw, sortOrder: $0.sortOrder) },
            items: items.map { i in
                Item(uuid: i.uuid, name: i.name, type: i.typeRaw, purity: i.purityRaw, grossWeight: i.grossWeight,
                     netWeight: i.netWeight, stoneWeight: i.stoneWeight, stoneDetails: i.stoneDetails,
                     ownerID: i.owner?.uuid, hasBill: i.hasBill, purchaseDate: i.purchaseDate,
                     purchasePrice: i.purchasePrice, jeweller: i.jeweller, billNumber: i.billNumber, huid: i.huid,
                     billRatePerGram: i.billRatePerGram, goldValue: i.goldValue, makingCharges: i.makingCharges,
                     makingPercent: i.makingPercent, wastageAmount: i.wastageAmount, wastagePercent: i.wastagePercent,
                     stoneCharges: i.stoneCharges, gstAmount: i.gstAmount, billStandardRate: i.billStandardRate, billCustomerName: i.billCustomerName, notes: i.notes, photo: i.photoData,
                     cutout: i.cutoutData, billPages: i.sortedBillPages.map(\.imageData), createdAt: i.createdAt)
            }
        )
    }

    /// Adds anything not already in the locker (matched by id). Returns how many items were added.
    @MainActor
    func restore(into context: ModelContext) throws -> Int {
        let existingMembers = try context.fetch(FetchDescriptor<FamilyMember>())
        var memberByID = Dictionary(uniqueKeysWithValues: existingMembers.map { ($0.uuid, $0) })
        for m in members where memberByID[m.uuid] == nil {
            let member = FamilyMember(name: m.name, relation: Relation(rawValue: m.relation) ?? .other, sortOrder: m.sortOrder)
            member.uuid = m.uuid
            context.insert(member)
            memberByID[m.uuid] = member
        }
        let existingItemIDs = Set(try context.fetch(FetchDescriptor<JewelItem>()).map(\.uuid))
        var added = 0
        for i in items where !existingItemIDs.contains(i.uuid) {
            let item = JewelItem(name: i.name, type: .other, purity: .k22, netWeight: i.netWeight)
            item.uuid = i.uuid
            item.typeRaw = i.type
            item.purityRaw = i.purity
            item.grossWeight = i.grossWeight
            item.stoneWeight = i.stoneWeight
            item.stoneDetails = i.stoneDetails
            item.hasBill = i.hasBill
            item.purchaseDate = i.purchaseDate
            item.purchasePrice = i.purchasePrice
            item.jeweller = i.jeweller
            item.billNumber = i.billNumber
            item.huid = i.huid
            item.billRatePerGram = i.billRatePerGram
            item.goldValue = i.goldValue
            item.makingCharges = i.makingCharges
            item.makingPercent = i.makingPercent
            item.wastageAmount = i.wastageAmount
            item.wastagePercent = i.wastagePercent
            item.stoneCharges = i.stoneCharges
            item.gstAmount = i.gstAmount
            item.billStandardRate = i.billStandardRate
            item.billCustomerName = i.billCustomerName ?? ""
            item.notes = i.notes
            item.photoData = i.photo
            item.cutoutData = i.cutout
            item.createdAt = i.createdAt
            context.insert(item)
            item.owner = i.ownerID.flatMap { memberByID[$0] }
            for (index, data) in i.billPages.enumerated() {
                let page = BillPage(imageData: data, order: index)
                context.insert(page)
                page.item = item
            }
            added += 1
        }
        try context.save()
        return added
    }
}
