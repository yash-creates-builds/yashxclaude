import XCTest
import SwiftData
import JewelCore
import BillParser
@testable import JewelLocker

@MainActor
final class AppModelTests: XCTestCase {
    private func makeContext() throws -> ModelContext {
        // The same schema, migration plan and two stores as the app — only in memory and without iCloud.
        ModelContext(try LockerStore.makeContainer(inMemory: true))
    }

    func testDraftFromParsedBillSavesItem() async throws {
        let context = try makeContext()
        var parsed = ParsedBill()
        parsed.itemType = .bangle
        parsed.purity = .k22
        parsed.netWeight = 30.12
        parsed.totalAmount = 200_000
        parsed.huid = "AB12CD"
        let model = ItemFormViewModel(mode: .create(ItemDraft(parsed: parsed, billImages: [])))
        XCTAssertTrue(model.draft.scannedFields.contains("net"))
        let saved = await model.save(in: context)
        let item = try XCTUnwrap(saved)
        XCTAssertEqual(item.netWeight, 30.12)
        XCTAssertEqual(item.type, .bangle)
        XCTAssertEqual(item.purchasePrice, 200_000)
        XCTAssertEqual(item.name, JewelleryType.bangle.localizedName)
        XCTAssertTrue(item.hasBill)
    }

    func testCannotSaveWithoutWeight() async throws {
        let context = try makeContext()
        let model = ItemFormViewModel(mode: .create(ItemDraft()))
        let saved = await model.save(in: context)
        XCTAssertNil(saved)
        XCTAssertTrue(model.showValidation)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<JewelItem>()), 0)
    }

    func testRenamingKeepsBillCheckButChangingWeightClearsIt() async throws {
        let context = try makeContext()
        let item = JewelItem(name: "Chain", type: .chain, purity: .k22, netWeight: 10)
        context.insert(item)
        item.lastCheckAskCount = 2
        try context.save()

        let rename = ItemFormViewModel(mode: .edit(item))
        rename.draft.name = "Wedding chain"
        _ = await rename.save(in: context)
        XCTAssertEqual(item.lastCheckAskCount, 2)

        let reweigh = ItemFormViewModel(mode: .edit(item))
        reweigh.draft.netWeight = "11"
        _ = await reweigh.save(in: context)
        XCTAssertNil(item.lastCheckAskCount)
    }

    func testUnsavedChangesAreNoticed() throws {
        let model = ItemFormViewModel(mode: .create(ItemDraft()))
        XCTAssertFalse(model.hasUnsavedChanges)
        model.draft.netWeight = "5"
        XCTAssertTrue(model.hasUnsavedChanges)
    }

    func testDuplicateFamilyFromTwoPhonesIsMerged() throws {
        let context = try makeContext()
        let first = FamilyMember(name: "Mom", relation: .mother, sortOrder: 0)
        let second = FamilyMember(name: "mom ", relation: .mother, sortOrder: 0)
        context.insert(first); context.insert(second)
        let ring = JewelItem(name: "Ring", type: .ring, purity: .k22, netWeight: 3)
        context.insert(ring)
        ring.owner = second
        try context.save()

        SyncCleanup.mergeDuplicateMembers(in: context)
        let members = try context.fetch(FetchDescriptor<FamilyMember>())
        XCTAssertEqual(members.count, 1)
        XCTAssertEqual(ring.owner?.uuid, members.first?.uuid)
    }

    func testNetWorthBreakdownByOwner() throws {
        let context = try makeContext()
        let mom = FamilyMember(name: "Mom", relation: .mother, sortOrder: 0)
        context.insert(mom)
        let a = JewelItem(name: "Haar", type: .necklace, purity: .k22, netWeight: 20)
        let b = JewelItem(name: "Ring", type: .ring, purity: .k18, netWeight: 4)
        context.insert(a); context.insert(b)
        a.owner = mom
        let model = NetWorthViewModel(items: [a, b], rate24k: 7000, deductionPercent: 8)
        XCTAssertEqual(model.summary.totalValue, 20 * 0.916 * 7000 + 4 * 0.75 * 7000, accuracy: 0.01)
        XCTAssertEqual(model.byOwner.first?.label, "Mom")
        XCTAssertEqual(model.byOwner.count, 2)
    }

    func testBackupRoundTrip() throws {
        let source = try makeContext()
        let item = JewelItem(name: "Chain", type: .chain, purity: .k22, netWeight: 10)
        source.insert(item)
        try source.save()
        let archive = try BackupArchive.make(from: source)
        let data = try JSONEncoder().encode(archive)
        let decoded = try JSONDecoder().decode(BackupArchive.self, from: data)

        let target = try makeContext()
        XCTAssertEqual(try decoded.restore(into: target), 1)
        XCTAssertEqual(try decoded.restore(into: target), 0) // no duplicates
    }
}

@MainActor
final class OwnerFilingTests: XCTestCase {
    func testMatchesFirstNameAndIgnoresHonorifics() {
        let asha = FamilyMember(name: "Asha", relation: .mother, sortOrder: 0)
        let ravi = FamilyMember(name: "Ravi Patel", relation: .me, sortOrder: 1)
        XCTAssertTrue(OwnerMatcher.match("Smt. Asha Patel", in: [ravi, asha]) === asha)
        XCTAssertTrue(OwnerMatcher.match("Ravi Patel", in: [asha, ravi]) === ravi)
        XCTAssertNil(OwnerMatcher.match("Meena Shah", in: [asha, ravi]))
    }

    func testNewNameOnBillCreatesFamilyMemberOnSave() async throws {
        let context = ModelContext(try LockerStore.makeContainer(inMemory: true))
        var parsed = ParsedBill()
        parsed.itemType = .coin
        parsed.purity = .k24
        parsed.netWeight = 1
        parsed.customerName = "Asha Patel"
        let model = ItemFormViewModel(mode: .create(ItemDraft(parsed: parsed, billImages: [])))
        model.resolveOwner(from: [])
        XCTAssertEqual(model.draft.newOwnerName, "Asha Patel")
        let saved = await model.save(in: context)
        let item = try XCTUnwrap(saved)
        XCTAssertEqual(item.owner?.name, "Asha Patel")
        XCTAssertEqual(item.billCustomerName, "Asha Patel")
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<FamilyMember>()), 1)
    }
}
