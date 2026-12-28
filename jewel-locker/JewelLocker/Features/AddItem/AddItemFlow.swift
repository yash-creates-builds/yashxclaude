import SwiftUI
import PhotosUI
import BillScanner
import BillParser
import PhotoStudio

/// Sheet: choose how to add → (scan → "We read it") → pre-filled form → save.
struct AddItemFlow: View {
    /// When adding from a person's page, the piece is filed under them.
    var presetOwner: FamilyMember? = nil
    var onSaved: (JewelItem) -> Void
    @Environment(\.dismiss) private var dismiss

    enum Stage { case choose, reading, form }
    @State private var stage: Stage = .choose
    @State private var draft = ItemDraft()
    @State private var showScanner = false
    @State private var billPick: PhotosPickerItem?
    @State private var readSummary: Int = 0
    @State private var pickError = false

    var body: some View {
        NavigationStack {
            Group {
                switch stage {
                case .choose: chooser
                case .reading: reading
                case .form:
                    ItemFormView(mode: .create(draft), readFieldCount: readSummary) { item in
                        onSaved(item)
                        dismiss()
                    }
                }
            }
            .animation(Motion.standard, value: stage)
        }
        .interactiveDismissDisabled(stage == .reading)
        .alert("Couldn't open that photo", isPresented: $pickError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Please try another photo, or scan the bill instead.")
        }
        .fullScreenCover(isPresented: $showScanner) {
            DocumentScannerView { images in
                showScanner = false
                Task { await read(images) }
            } onCancel: {
                showScanner = false
            }
            .ignoresSafeArea()
        }
        .onChange(of: billPick) { _, newValue in
            guard let newValue else { return }
            Task {
                let data = try? await newValue.loadTransferable(type: Data.self)
                if let data, let image = await Task.detached(operation: { UIImage(data: data) }).value {
                    await read([image])
                } else {
                    pickError = true
                }
                billPick = nil
            }
        }
    }

    // MARK: Stages

    private var chooser: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                SectionHeader(label: "Add jewellery", title: "How would you like to add it?")
                    .padding(.top, 12)

                if DocumentScannerView.isSupported {
                    choiceButton(illustration: .bill, title: "Scan the bill",
                                 subtitle: "We read the weight, purity and price for you.") { showScanner = true }
                }
                PhotosPicker(selection: $billPick, matching: .images) {
                    choiceLabel(illustration: .magnifier, title: "Choose a photo of the bill",
                                subtitle: "Already have a picture of the bill? Use it.")
                }
                .buttonStyle(.plain)

                choiceButton(illustration: .necklace, title: "Add without a bill",
                             subtitle: "For inherited or gifted pieces. Just weight and purity.") {
                    draft = ItemDraft()
                    draft.owner = presetOwner
                    readSummary = 0
                    stage = .form
                }
            }
            .pageStyle()
        }
        .background(Color.paper)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
        }
    }

    private var reading: some View {
        VStack(spacing: 20) {
            Spacer()
            IllustrationView(illustration: .magnifier)
                .frame(width: 120, height: 120)
            Text("Reading your bill…")
                .font(JLFont.serif(28, .regular, relativeTo: .title))
                .foregroundStyle(.ink)
            Text("This happens on your phone. Nothing is uploaded.")
                .font(.subheadline)
                .foregroundStyle(.inkSoft)
            ProgressView().tint(.sindoor)
            Spacer()
        }
        .frame(maxWidth: .infinity)
        .background(Color.paper)
    }

    private func choiceButton(illustration: Illustration, title: LocalizedStringKey, subtitle: LocalizedStringKey,
                              action: @escaping () -> Void) -> some View {
        Button(action: action) { choiceLabel(illustration: illustration, title: title, subtitle: subtitle) }
            .buttonStyle(.plain)
    }

    private func choiceLabel(illustration: Illustration, title: LocalizedStringKey, subtitle: LocalizedStringKey) -> some View {
        HStack(spacing: 16) {
            IllustrationView(illustration: illustration)
                .frame(width: 58, height: 58)
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(JLFont.serif(22, .medium, relativeTo: .title3))
                    .foregroundStyle(.ink)
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.light))
                .foregroundStyle(.sindoor)
        }
        .hairlineCard()
        .contentShape(Rectangle())
    }

    // MARK: Reading

    private func read(_ images: [UIImage]) async {
        guard !images.isEmpty, stage != .reading else { return }
        stage = .reading
        // Shrink once, up front: a 10-page scan at full size can use hundreds of MB.
        let images = await Task.detached(priority: .userInitiated) {
            images.map { ImageTools.normalized($0, maxDimension: ItemFormViewModel.maxImageDimension) }
        }.value
        let lines = (try? await TextRecognizer.recognizeLines(in: images)) ?? []
        let parsed = BillParser().parse(lines: lines)
        draft = ItemDraft(parsed: parsed, billImages: images)
        if let presetOwner { draft.owner = presetOwner }
        readSummary = parsed.foundFieldCount
        // A short beat so "We read it" registers, then the pre-filled form.
        try? await Task.sleep(for: .milliseconds(400))
        stage = .form
    }
}
