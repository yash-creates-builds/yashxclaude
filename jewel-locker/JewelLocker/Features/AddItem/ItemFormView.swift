import SwiftUI
import SwiftData
import PhotosUI
import JewelCore
import BillScanner

/// Pre-filled, editable form. Big tap targets, chips instead of typing where possible.
struct ItemFormView: View {
    var readFieldCount = 0
    var onSaved: (JewelItem) -> Void

    @State private var model: ItemFormViewModel
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(RatesStore.self) private var rates
    @Query(sort: \FamilyMember.sortOrder) private var members: [FamilyMember]

    @State private var photoPick: PhotosPickerItem?
    @State private var billPick: PhotosPickerItem?
    @State private var showCamera = false
    @State private var showScanner = false
    @State private var showBreakdown = false
    @State private var addingPerson = false
    @State private var newPersonName = ""
    @State private var confirmDiscard = false
    @State private var pickError = false

    init(mode: ItemFormViewModel.Mode, readFieldCount: Int = 0, onSaved: @escaping (JewelItem) -> Void) {
        _model = State(initialValue: ItemFormViewModel(mode: mode))
        self.readFieldCount = readFieldCount
        self.onSaved = onSaved
    }

    var body: some View {
        @Bindable var model = model
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                header
                photoSection
                typeSection
                FormField(label: "Name", text: $model.draft.name,
                          prompt: Text(verbatim: model.draft.type.localizedName))
                puritySection
                weightSection
                ownerSection
                billSection
                FormField(label: "Notes", text: $model.draft.notes, prompt: Text("Who gave it, occasion, where it's kept…"))
            }
            .pageStyle()
            .padding(.top, 8)
            .padding(.bottom, 120)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color.paper)
        .safeAreaInset(edge: .bottom) { saveBar }
        .screenTitle(model.isEditing ? "Edit piece" : "New piece")
        .interactiveDismissDisabled(model.hasUnsavedChanges || model.isSaving)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") {
                    if model.hasUnsavedChanges { confirmDiscard = true } else { dismiss() }
                }
                .disabled(model.isSaving)
            }
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { hideKeyboard() }
            }
        }
        .confirmationDialog("Discard changes?", isPresented: $confirmDiscard, titleVisibility: .visible) {
            Button("Discard", role: .destructive) { dismiss() }
            Button("Keep editing", role: .cancel) {}
        } message: {
            Text("What you've entered for this piece will not be saved.")
        }
        .fullScreenCover(isPresented: $showCamera) {
            CameraPicker { image in Task { await model.setPhoto(image) } }.ignoresSafeArea()
        }
        .fullScreenCover(isPresented: $showScanner) {
            DocumentScannerView { images in
                showScanner = false
                Task { await model.addBillImages(images) }
            } onCancel: { showScanner = false }
            .ignoresSafeArea()
        }
        .onChange(of: photoPick) { _, item in
            guard let item else { return }
            Task {
                if let image = await loadImage(item) { await model.setPhoto(image) }
                photoPick = nil
            }
        }
        .onChange(of: billPick) { _, item in
            guard let item else { return }
            Task {
                if let image = await loadImage(item) { await model.addBillImages([image]) }
                billPick = nil
            }
        }
        .alert("Add a family member", isPresented: $addingPerson) {
            TextField("Name", text: $newPersonName)
            Button("Add") { addPerson() }
            Button("Cancel", role: .cancel) { newPersonName = "" }
        }
        .alert("Couldn't open that photo", isPresented: $pickError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Please try another photo, or take a new one.")
        }
        .alert("Couldn't save", isPresented: $model.saveFailed) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Something went wrong while saving. Nothing was lost — please try again.")
        }
        .sensoryFeedback(.error, trigger: model.showValidation)
        .onAppear { model.resolveOwner(from: members) }
        .task { await model.loadExistingImages() }
    }

    // MARK: Sections

    @ViewBuilder private var header: some View {
        if model.isEditing {
            SectionHeader(label: "Edit", title: "Update details")
        } else if model.draft.hasBill {
            SectionHeader(label: "We read it", title: "Please check the details")
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "doc.text.viewfinder")
                    .font(.title3.weight(.light))
                    .foregroundStyle(.sindoor)
                Group {
                    if readFieldCount > 0 {
                        Text("We found \(readFieldCount) details on your bill. Anything marked “from bill” was read automatically — please correct it if needed.")
                    } else {
                        Text("We couldn't read this bill clearly. Please fill in the weight and purity — the bill photo is saved.")
                    }
                }
                .font(.subheadline)
                .foregroundStyle(.ink)
                .fixedSize(horizontal: false, vertical: true)
            }
            .hairlineCard()
        } else {
            SectionHeader(label: "New piece", title: "Tell us about it")
        }
    }

    private var photoSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            StudioTile(cutout: model.previewCutout, photo: model.previewPhoto,
                       tileIndex: model.existingItem?.tileIndex ?? 0, placeholder: model.draft.type.illustration)
                .frame(maxWidth: 260)
                .overlay {
                    if model.isProcessingPhoto {
                        ProgressView().padding(12).background(.ultraThinMaterial, in: Circle())
                    }
                }
                .frame(maxWidth: .infinity)
            FlowLayout(spacing: 10) {
                Button { showCamera = true } label: { Label("Take a photo", systemImage: "camera") }
                    .buttonStyle(.outline(.small))
                PhotosPicker(selection: $photoPick, matching: .images) {
                    Label("Choose photo", systemImage: "photo")
                }
                .buttonStyle(.outline(.small))
                if model.hasAnyPhoto {
                    Button(role: .destructive) { model.removePhoto() } label: {
                        Label("Remove photo", systemImage: "trash")
                    }
                    .buttonStyle(.outline(.small))
                }
            }
            .frame(maxWidth: .infinity)
            Text("We cut out the jewellery and place it on a studio tile. Your original photo is kept too.")
                .font(.caption)
                .foregroundStyle(.inkSoft)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
        }
    }

    private var typeSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            FieldLabel(text: "What is it?", scanned: model.draft.scannedFields.contains("type"))
            FlowLayout(spacing: 8) {
                ForEach(JewelleryType.allCases) { type in
                    Chip(title: type.localizedName, isSelected: model.draft.type == type) {
                        model.draft.type = type
                    }
                }
            }
        }
    }

    private var puritySection: some View {
        VStack(alignment: .leading, spacing: 10) {
            FieldLabel(text: "Purity", scanned: model.draft.scannedFields.contains("purity"))
            FlowLayout(spacing: 8) {
                ForEach(purityChoices) { purity in
                    Chip(title: purity.longLabel, isSelected: model.draft.purity == purity) {
                        model.draft.purity = purity
                    }
                }
            }
            Text("Look for 916 (22K), 750 (18K) or 585 (14K) stamped on the piece or written on the bill.")
                .font(.caption)
                .foregroundStyle(.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// The four common purities, plus whatever the bill said if it's a rarer one (23K, 20K, 995…).
    private var purityChoices: [Purity] {
        Purity.common.contains(model.draft.purity) ? Purity.common : Purity.common + [model.draft.purity]
    }

    private var weightSection: some View {
        @Bindable var model = model
        return VStack(alignment: .leading, spacing: 18) {
            WeightCard(net: $model.draft.netWeight, gross: $model.draft.grossWeight, stone: $model.draft.stoneWeight,
                       scannedNet: model.draft.scannedFields.contains("net"),
                       scannedGross: model.draft.scannedFields.contains("gross"),
                       scannedStone: model.draft.scannedFields.contains("stone"),
                       purity: model.draft.purity, rate24k: rates.rate24k,
                       showError: model.showValidation && !model.draft.canSave)
            FormField(label: "Stones / diamonds (description only)", text: $model.draft.stoneDetails,
                      prompt: Text("e.g. 12 small diamonds, 1 ruby"))
            Text("Value is for gold only. Diamonds and stones are stored for your records but not valued.")
                .font(.caption)
                .foregroundStyle(.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var ownerSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            FieldLabel(text: "Whose is it?", scanned: model.draft.scannedFields.contains("owner"))
            if !model.draft.billCustomerName.isEmpty {
                Text("Bill is in the name of \(model.draft.billCustomerName)")
                    .font(.caption)
                    .foregroundStyle(.inkSoft)
            }
            FlowLayout(spacing: 8) {
                if let newName = model.draft.newOwnerName {
                    Chip(title: String(localized: "\(newName) · new"), isSelected: model.draft.owner == nil) {
                        // Tap again to not add this person.
                        if model.draft.owner == nil { model.draft.newOwnerName = nil }
                        model.draft.owner = nil
                    }
                }
                ForEach(members) { member in
                    Chip(title: member.name, isSelected: model.draft.owner?.uuid == member.uuid) {
                        model.draft.owner = (model.draft.owner?.uuid == member.uuid) ? nil : member
                    }
                }
                Button { addingPerson = true } label: {
                    Label("Add person", systemImage: "plus")
                        .font(.subheadline)
                        .padding(.horizontal, 12)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(.sindoor)
            }
        }
    }

    private var billSection: some View {
        @Bindable var model = model
        return VStack(alignment: .leading, spacing: 18) {
            MiniLabel(text: "The bill")
            Toggle(isOn: $model.draft.hasBill) {
                Text("I have the bill").foregroundStyle(.ink)
            }
            .tint(.sindoor)

            if model.draft.hasBill {
                billPhotos
                Toggle(isOn: $model.draft.hasPurchaseDate) { Text("I know the purchase date").foregroundStyle(.ink) }
                    .tint(.sindoor)
                if model.draft.hasPurchaseDate {
                    DatePicker("Bought on", selection: $model.draft.purchaseDate, in: ...Date.now, displayedComponents: .date)
                        .foregroundStyle(.ink)
                }
                FormField(label: "Total paid (bill total)", text: $model.draft.purchasePrice, unit: "₹",
                          keyboard: .decimalPad, scanned: model.draft.scannedFields.contains("price"))
                FormField(label: "Jeweller", text: $model.draft.jeweller,
                          scanned: model.draft.scannedFields.contains("jeweller"))
                FormField(label: "Name on bill", text: $model.draft.billCustomerName,
                          scanned: model.draft.scannedFields.contains("customer"))
                AdaptiveRow { billNumberAndHUID }
                DisclosureGroup(isExpanded: $showBreakdown) {
                    VStack(alignment: .leading, spacing: 18) {
                        FormField(label: "Gold rate on bill (per gram)", text: $model.draft.ratePerGram, unit: "₹/gm",
                                  keyboard: .decimalPad, scanned: model.draft.scannedFields.contains("rate"))
                        FormField(label: "Gold value", text: $model.draft.goldValue, unit: "₹",
                                  keyboard: .decimalPad, scanned: model.draft.scannedFields.contains("goldValue"))
                        AdaptiveRow {
                            FormField(label: "Making charges", text: $model.draft.makingCharges, unit: "₹",
                                      keyboard: .decimalPad, scanned: model.draft.scannedFields.contains("making"))
                            FormField(label: "Making %", text: $model.draft.makingPercent, unit: "%",
                                      keyboard: .decimalPad, scanned: model.draft.scannedFields.contains("makingPercent"))
                        }
                        AdaptiveRow {
                            FormField(label: "Wastage", text: $model.draft.wastageAmount, unit: "₹",
                                      keyboard: .decimalPad, scanned: model.draft.scannedFields.contains("wastage"))
                            FormField(label: "Wastage %", text: $model.draft.wastagePercent, unit: "%",
                                      keyboard: .decimalPad, scanned: model.draft.scannedFields.contains("wastagePercent"))
                        }
                        FormField(label: "Stone charges", text: $model.draft.stoneCharges, unit: "₹",
                                  keyboard: .decimalPad, scanned: model.draft.scannedFields.contains("stoneCharges"))
                        FormField(label: "GST (total)", text: $model.draft.gstAmount, unit: "₹",
                                  keyboard: .decimalPad, scanned: model.draft.scannedFields.contains("gst"))
                    }
                    .padding(.top, 14)
                } label: {
                    Text("Bill breakdown (for the bill check)")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.ink)
                }
                .tint(.sindoor)
            }
        }
        .animation(Motion.standard, value: model.draft.hasBill)
    }

    @ViewBuilder private var billNumberAndHUID: some View {
        @Bindable var model = model
        FormField(label: "Bill number", text: $model.draft.billNumber,
                  scanned: model.draft.scannedFields.contains("billNumber"))
        FormField(label: "HUID (6 letters/numbers)", text: $model.draft.huid,
                  scanned: model.draft.scannedFields.contains("huid"), capitalize: true)
    }

    private var billPhotos: some View {
        let saved = (model.existingItem?.sortedBillPages ?? []).filter { !model.draft.removedPageIDs.contains($0.uuid) }
        let fresh = model.draft.newBillImages
        let total = saved.count + fresh.count
        return VStack(alignment: .leading, spacing: 10) {
            if total > 0 {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(Array(saved.enumerated()), id: \.element.uuid) { index, page in
                            removable(label: Text("Remove bill page \(index + 1)")) { model.removeSavedPage(page) } content: {
                                BillPageThumbnail(page: page, rotation: index.isMultiple(of: 2) ? -2 : 1.5,
                                                  label: Text("Bill page \(index + 1) of \(total)"))
                            }
                        }
                        ForEach(Array(fresh.enumerated()), id: \.offset) { offset, image in
                            let index = saved.count + offset
                            removable(label: Text("Remove bill page \(index + 1)")) { model.removeNewBillImage(at: offset) } content: {
                                BillPaperCard(image: image, rotation: index.isMultiple(of: 2) ? -2 : 1.5,
                                              label: Text("Bill page \(index + 1) of \(total)"))
                            }
                        }
                    }
                    .padding(.vertical, 8)
                }
            }
            FlowLayout(spacing: 10) {
                if DocumentScannerView.isSupported {
                    Button { showScanner = true } label: { Label("Scan bill", systemImage: "doc.viewfinder") }
                        .buttonStyle(.outline(.small))
                }
                PhotosPicker(selection: $billPick, matching: .images) {
                    Label("Choose bill photo", systemImage: "photo")
                }
                .buttonStyle(.outline(.small))
            }
        }
    }

    private func removable<Content: View>(label: Text, action: @escaping () -> Void,
                                          @ViewBuilder content: () -> Content) -> some View {
        content()
            .frame(width: 120, height: 160)
            .overlay(alignment: .topTrailing) {
                Button(action: action) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title3)
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(Color.onSindoor, Color.sindoor)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(label)
                .offset(x: 12, y: -12)
            }
    }

    private func loadImage(_ item: PhotosPickerItem) async -> UIImage? {
        do {
            guard let data = try await item.loadTransferable(type: Data.self),
                  let image = await Task.detached(operation: { UIImage(data: data) }).value else {
                pickError = true
                return nil
            }
            return image
        } catch {
            pickError = true
            return nil
        }
    }

    private var saveBar: some View {
        VStack(spacing: 0) {
            HairlineDivider()
            Button {
                hideKeyboard()
                Task {
                    if let item = await model.save(in: modelContext) {
                        onSaved(item)
                        if model.isEditing { dismiss() }
                    }
                }
            } label: {
                HStack(spacing: 10) {
                    if model.isSaving { ProgressView().tint(.onSindoor) }
                    model.isEditing ? Text("Save changes") : Text("Save to locker")
                }
            }
            .disabled(model.isSaving || model.isProcessingPhoto)
            .buttonStyle(.sindoor(.large))
            .padding(.horizontal, Metrics.gutter)
            .padding(.vertical, 12)
        }
        .background(Color.paper)
    }

    private func addPerson() {
        let name = newPersonName.trimmingCharacters(in: .whitespacesAndNewlines)
        newPersonName = ""
        guard !name.isEmpty else { return }
        if let existing = members.first(where: { $0.name.compare(name, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame }) {
            model.draft.owner = existing
            return
        }
        let member = FamilyMember(name: name, relation: .other, sortOrder: (members.map(\.sortOrder).max() ?? -1) + 1)
        modelContext.insert(member)
        if modelContext.saveOrLog("adding a family member") { model.draft.owner = member }
    }
}

// MARK: - Form pieces

@MainActor func hideKeyboard() {
    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
}

/// Two fields side by side, or stacked when the text size makes them too narrow.
struct AdaptiveRow<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: 16) { content }
            VStack(alignment: .leading, spacing: 18) { content }
        }
    }
}

struct FieldLabel: View {
    let text: LocalizedStringKey
    var scanned: Bool

    var body: some View {
        HStack(spacing: 8) {
            Text(text)
                .font(.footnote.weight(.medium))
                .foregroundStyle(.inkSoft)
            if scanned {
                Label("from bill", systemImage: "doc.text.viewfinder")
                    .font(.caption2)
                    .foregroundStyle(.sindoor)
                    .labelStyle(.titleAndIcon)
            }
        }
    }
}

struct FormField: View {
    let label: LocalizedStringKey
    @Binding var text: String
    var unit: String?
    var keyboard: UIKeyboardType = .default
    var scanned = false
    var capitalize = false
    var error: String?
    var prompt: Text?

    init(label: LocalizedStringKey, text: Binding<String>, unit: String? = nil, keyboard: UIKeyboardType = .default,
         scanned: Bool = false, capitalize: Bool = false, error: String? = nil, prompt: Text? = nil) {
        self.label = label
        _text = text
        self.unit = unit
        self.keyboard = keyboard
        self.scanned = scanned
        self.capitalize = capitalize
        self.error = error
        self.prompt = prompt
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            FieldLabel(text: label, scanned: scanned)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                TextField(label, text: $text, prompt: prompt)
                    .keyboardType(keyboard)
                    .textInputAutocapitalization(capitalize ? .characters : .sentences)
                    .autocorrectionDisabled(keyboard == .decimalPad || capitalize)
                    .font(.title3)
                    .foregroundStyle(.ink)
                if let unit {
                    Text(verbatim: unit).font(.subheadline).foregroundStyle(.inkSoft)
                }
            }
            Rectangle()
                .fill(error == nil ? Color.fieldBorder : Color.sindoor)
                .frame(height: error == nil ? Metrics.hairline : 1)
            if let error {
                Text(verbatim: error).font(.caption).foregroundStyle(.sindoor)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
