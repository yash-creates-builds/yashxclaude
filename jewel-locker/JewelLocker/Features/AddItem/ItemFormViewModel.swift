import SwiftUI
import SwiftData
import Observation
import PhotoStudio

@Observable
@MainActor
final class ItemFormViewModel {
    enum Mode {
        case create(ItemDraft)
        case edit(JewelItem)
    }

    let mode: Mode
    var draft: ItemDraft
    var isProcessingPhoto = false
    var showValidation = false

    init(mode: Mode) {
        self.mode = mode
        switch mode {
        case .create(let draft): self.draft = draft
        case .edit(let item): self.draft = ItemDraft(item: item)
        }
    }

    var isEditing: Bool {
        if case .edit = mode { return true }
        return false
    }

    var existingItem: JewelItem? {
        if case .edit(let item) = mode { return item }
        return nil
    }

    /// Preview for the studio tile: new cut-out → new photo → existing.
    var previewCutout: UIImage? { draft.newCutout ?? (draft.newPhoto == nil ? existingItem?.cutoutImage() : nil) }
    var previewPhoto: UIImage? { draft.newPhoto ?? existingItem?.photoImage() }

    /// After a scan: put the piece under the person named on the bill.
    /// Known person → selected. New name → offered as a new family member (created on save).
    func resolveOwner(from members: [FamilyMember]) {
        guard !isEditing, draft.owner == nil, draft.newOwnerName == nil else { return }
        let name = draft.billCustomerName.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return }
        if let member = OwnerMatcher.match(name, in: members) {
            draft.owner = member
        } else {
            draft.newOwnerName = name
        }
        draft.scannedFields.insert("owner")
    }

    func setPhoto(_ image: UIImage) async {
        isProcessingPhoto = true
        draft.newPhoto = image
        draft.newCutout = try? await SubjectLifter.liftSubject(from: image)
        isProcessingPhoto = false
    }

    func addBillImages(_ images: [UIImage]) {
        draft.newBillImages += images
        draft.hasBill = true
    }

    func removeNewBillImage(at index: Int) {
        guard draft.newBillImages.indices.contains(index) else { return }
        draft.newBillImages.remove(at: index)
    }

    /// Saves and returns the item, or nil if required fields are missing.
    func save(in context: ModelContext) -> JewelItem? {
        guard draft.canSave, let net = draft.netWeightValue else {
            showValidation = true
            return nil
        }
        let item: JewelItem
        switch mode {
        case .create:
            item = JewelItem(name: draft.displayName, type: draft.type, purity: draft.purity, netWeight: net)
            context.insert(item)
        case .edit(let existing):
            item = existing
            // Bill numbers may have changed — ask for a fresh check.
            item.lastCheckAskCount = nil
        }
        if draft.owner == nil, let newName = draft.newOwnerName?.trimmingCharacters(in: .whitespaces), !newName.isEmpty {
            let count = (try? context.fetchCount(FetchDescriptor<FamilyMember>())) ?? 0
            let member = FamilyMember(name: newName, relation: .other, sortOrder: count)
            context.insert(member)
            draft.owner = member
        }
        draft.apply(to: item)

        if let photo = draft.newPhoto {
            item.photoData = ImageTools.jpegData(photo)
            item.cutoutData = draft.newCutout.flatMap { ImageTools.pngData($0) }
        }
        let start = item.billPages.count
        for (offset, image) in draft.newBillImages.enumerated() {
            guard let data = PhotoProcessor.billData(image) else { continue }
            let page = BillPage(imageData: data, order: start + offset)
            context.insert(page)
            page.item = item
        }
        item.hasBill = item.hasBill || !item.billPages.isEmpty
        item.updatedAt = .now
        try? context.save()
        return item
    }
}
