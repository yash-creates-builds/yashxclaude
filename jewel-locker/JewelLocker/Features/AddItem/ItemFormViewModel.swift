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

    /// Photos are shrunk to this size as soon as they arrive, so a multi-page scan can't use up memory.
    static let maxImageDimension: CGFloat = 2400

    let mode: Mode
    var draft: ItemDraft
    var isProcessingPhoto = false
    var isSaving = false
    var showValidation = false
    var saveFailed = false
    /// The saved item's current photo, loaded in the background (edit mode).
    var existingCutout: UIImage?
    var existingPhoto: UIImage?
    private let initialFingerprint: String
    private let initialBillFingerprint: String

    init(mode: Mode) {
        self.mode = mode
        let draft: ItemDraft
        switch mode {
        case .create(let d): draft = d
        case .edit(let item): draft = ItemDraft(item: item)
        }
        self.draft = draft
        initialFingerprint = draft.fingerprint
        initialBillFingerprint = draft.billFingerprint
    }

    var isEditing: Bool {
        if case .edit = mode { return true }
        return false
    }

    var existingItem: JewelItem? {
        if case .edit(let item) = mode { return item }
        return nil
    }

    /// True when closing would lose something: a scanned bill, or anything typed.
    var hasUnsavedChanges: Bool {
        if case .create(let start) = mode, !start.newBillImages.isEmpty { return true }
        return draft.fingerprint != initialFingerprint
    }

    /// Preview for the studio tile: new cut-out → new photo → existing (unless removed).
    var previewCutout: UIImage? { draft.newCutout ?? (draft.newPhoto == nil && !draft.removePhoto ? existingCutout : nil) }
    var previewPhoto: UIImage? { draft.newPhoto ?? (draft.removePhoto ? nil : existingPhoto) }
    var hasAnyPhoto: Bool { previewCutout != nil || previewPhoto != nil }

    func loadExistingImages() async {
        guard let item = existingItem else { return }
        let stamp = item.imageStamp
        existingCutout = await ImageCache.shared.image(for: item.cutoutData, key: "cut-\(stamp)", maxDimension: 600)
        existingPhoto = await ImageCache.shared.image(for: item.photoData, key: "photo-\(stamp)", maxDimension: 600)
    }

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
        let small = await Self.shrink(image)
        draft.newPhoto = small
        draft.removePhoto = false
        // Cut-out is best effort: the Simulator and some photos can't be lifted → the photo itself is shown.
        draft.newCutout = try? await SubjectLifter.liftSubject(from: small)
        isProcessingPhoto = false
    }

    func removePhoto() {
        draft.newPhoto = nil
        draft.newCutout = nil
        draft.removePhoto = existingItem?.photoData != nil
    }

    func addBillImages(_ images: [UIImage]) async {
        var shrunk: [UIImage] = []
        for image in images { shrunk.append(await Self.shrink(image)) }
        draft.newBillImages += shrunk
        draft.hasBill = true
    }

    func removeNewBillImage(at index: Int) {
        guard draft.newBillImages.indices.contains(index) else { return }
        draft.newBillImages.remove(at: index)
    }

    func removeSavedPage(_ page: BillPage) {
        draft.removedPageIDs.insert(page.uuid)
    }

    private static func shrink(_ image: UIImage) async -> UIImage {
        await Task.detached(priority: .userInitiated) {
            ImageTools.normalized(image, maxDimension: maxImageDimension)
        }.value
    }

    /// Saves and returns the item, or nil if required fields are missing or saving failed.
    /// Image encoding runs in the background so the screen never freezes; a second tap is ignored.
    func save(in context: ModelContext) async -> JewelItem? {
        guard !isSaving else { return nil }
        guard draft.canSave, let net = draft.netWeightValue else {
            showValidation = true
            return nil
        }
        isSaving = true
        defer { isSaving = false }

        let photo = draft.newPhoto, cutout = draft.newCutout, bills = draft.newBillImages
        let encoded = await Task.detached(priority: .userInitiated) {
            (photo: photo.flatMap { ImageTools.jpegData($0, maxDimension: 2048, quality: 0.8) },
             cutout: cutout.flatMap { ImageTools.pngData($0) },
             bills: bills.compactMap { ImageTools.jpegData($0, maxDimension: 2400, quality: 0.75) })
        }.value

        let item: JewelItem
        switch mode {
        case .create:
            item = JewelItem(name: draft.displayName, type: draft.type, purity: draft.purity, netWeight: net)
            context.insert(item)
        case .edit(let existing):
            item = existing
            // Only a change to the bill's numbers makes the last check out of date.
            if draft.billFingerprint != initialBillFingerprint { item.lastCheckAskCount = nil }
        }
        if draft.owner == nil, let newName = draft.newOwnerName?.trimmingCharacters(in: .whitespaces), !newName.isEmpty {
            let members = (try? context.fetch(FetchDescriptor<FamilyMember>())) ?? []
            let member = FamilyMember(name: newName, relation: .other, sortOrder: (members.map(\.sortOrder).max() ?? -1) + 1)
            context.insert(member)
            draft.owner = member
        }
        draft.apply(to: item)

        if draft.removePhoto {
            item.photoData = nil
            item.cutoutData = nil
        }
        if let photoData = encoded.photo {
            item.photoData = photoData
            item.cutoutData = encoded.cutout
        }
        for page in item.billPages where draft.removedPageIDs.contains(page.uuid) {
            context.delete(page)
        }
        let start = (item.billPages.map(\.order).max() ?? -1) + 1
        for (offset, data) in encoded.bills.enumerated() {
            let page = BillPage(imageData: data, order: start + offset)
            context.insert(page)
            page.item = item
        }
        item.hasBill = draft.hasBill || !encoded.bills.isEmpty || item.billPages.contains { !draft.removedPageIDs.contains($0.uuid) }
        item.updatedAt = .now
        guard context.saveOrLog("saving a piece") else {
            saveFailed = true
            return nil
        }
        return item
    }
}
