import SwiftUI
import SwiftData
import PhotosUI
import JewelCore
import ValuationEngine

struct ItemDetailView: View {
    @Bindable var item: JewelItem
    var celebrate = false

    @Environment(RatesStore.self) private var rates
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @AppStorage(SettingsKey.deductionPercent) private var deduction = ValuationEngine.defaultDeductionPercent

    @State private var showEdit = false
    @State private var confirmDelete = false
    @State private var showCamera = false
    @State private var pickerItem: PhotosPickerItem?
    @State private var isProcessingPhoto = false
    @State private var shimmerNow = false
    @State private var viewingBill: BillPage?
    @State private var showManualRate = false
    @State private var savedTick = 0

    private var value: Double? { item.value(rate24k: rates.rate24k) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                hero
                titleBlock
                valueBlock
                detailsBlock
                billBlock
                if !item.notes.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        MiniLabel(text: "Notes")
                        Text(item.notes).font(.body).foregroundStyle(.ink)
                    }
                }
                Button(role: .destructive) { confirmDelete = true } label: {
                    Text("Remove from locker")
                }
                .buttonStyle(.outline)
                .padding(.top, 8)
            }
            .pageStyle()
            .padding(.bottom, 40)
        }
        .background(Color.paper)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Edit") { showEdit = true }
            }
        }
        .sheet(isPresented: $showEdit) {
            NavigationStack { ItemFormView(mode: .edit(item)) { _ in } }
        }
        .sheet(item: $viewingBill) { page in BillViewer(page: page) }
        .sheet(isPresented: $showManualRate) { ManualRateSheet() }
        .fullScreenCover(isPresented: $showCamera) {
            CameraPicker { image in Task { await usePhoto(image) } }
                .ignoresSafeArea()
        }
        .confirmationDialog("Remove this piece from your locker?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Remove", role: .destructive) {
                modelContext.delete(item)
                try? modelContext.save()
                dismiss()
            }
        } message: {
            Text("Its photos and bill will be deleted from this phone.")
        }
        .onChange(of: pickerItem) { _, newValue in
            guard let newValue else { return }
            Task {
                if let data = try? await newValue.loadTransferable(type: Data.self), let image = UIImage(data: data) {
                    await usePhoto(image)
                }
                pickerItem = nil
            }
        }
        .onAppear {
            if celebrate { shimmerNow = true; savedTick += 1 }
        }
        .sensoryFeedback(.success, trigger: savedTick)
    }

    // MARK: Sections

    private var hero: some View {
        StudioTile(cutout: item.cutoutImage(maxDimension: 1200), photo: item.photoImage(maxDimension: 1200),
                   tileIndex: item.tileIndex, placeholder: item.type.illustration, shimmer: shimmerNow)
            .overlay {
                if isProcessingPhoto {
                    VStack(spacing: 10) {
                        ProgressView()
                        Text("Placing your jewellery on the tile…").font(.caption).foregroundStyle(.ink)
                    }
                    .padding(14)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: Metrics.corner))
                }
            }
            .overlay(alignment: .bottomTrailing) {
                Menu {
                    Button { showCamera = true } label: { Label("Take a photo", systemImage: "camera") }
                    PhotosPicker(selection: $pickerItem, matching: .images) {
                        Label("Choose a photo", systemImage: "photo")
                    }
                } label: {
                    Image(systemName: item.photoData == nil ? "camera" : "camera.rotate")
                        .font(.system(size: 17, weight: .light))
                        .foregroundStyle(.sindoor)
                        .padding(10)
                        .background(Circle().fill(Color.paper))
                        .overlay(Circle().stroke(Color.goldHairline, lineWidth: Metrics.hairline))
                }
                .padding(12)
                .accessibilityLabel(Text("Add or change photo"))
            }
            .padding(.top, 8)
    }

    private var titleBlock: some View {
        VStack(alignment: .leading, spacing: 8) {
            MiniLabel(text: LocalizedStringKey(item.type.localizedName))
            Text(item.name)
                .font(JLFont.serif(36, .regular, relativeTo: .largeTitle))
                .foregroundStyle(.ink)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 6) {
                Text(verbatim: item.weightPurityLine)
                if let owner = item.owner {
                    Text(verbatim: "·")
                    Text(verbatim: owner.name)
                }
            }
            .font(.subheadline)
            .foregroundStyle(.inkSoft)
        }
    }

    /// Clean value section, no box: Worth today | You paid, then P&L and likely resale.
    private var valueBlock: some View {
        VStack(alignment: .leading, spacing: 12) {
            MiniLabel(text: "Value")
            if let value {
                let paid = item.purchasePrice.flatMap { $0 > 0 ? $0 : nil }
                ValueCompare(leftLabel: "Worth today", left: value,
                             rightLabel: "You paid", right: paid,
                             rightNote: paid == nil ? "No bill" : nil,
                             profit: paid.map { value - $0 }, base: paid)
                let range = ValuationEngine.resaleRange(value: value, deductionPercent: deduction)
                HStack(alignment: .firstTextBaseline) {
                    Text("Likely resale")
                    Spacer()
                    ValueText(amount: range.lowerBound, style: .compact)
                    Text(verbatim: "–")
                    ValueText(amount: range.upperBound, style: .compact)
                }
                .font(.subheadline)
                .foregroundStyle(.ink)
                .padding(.vertical, 10)
                .overlay(alignment: .top) { HairlineDivider() }
                .overlay(alignment: .bottom) { HairlineDivider() }
                Text("Gold only. Stones and making charges are not counted.")
                    .font(.caption)
                    .foregroundStyle(.inkSoft)
            } else {
                Text("Add today's gold rate to see what this is worth.")
                    .font(.subheadline)
                    .foregroundStyle(.ink)
                Button("Add today's rate") { showManualRate = true }
                    .buttonStyle(.sindoor(.small))
            }
        }
    }

    private var billBlock: some View {
        VStack(alignment: .leading, spacing: 12) {
            MiniLabel(text: "The bill")
            let pages = item.sortedBillPages
            if pages.isEmpty {
                (item.hasBill ? Text("No bill photo saved.") : Text("No bill — inherited or gifted."))
                    .font(.subheadline)
                    .foregroundStyle(.inkSoft)
                Button("Add bill photo") { showEdit = true }
                    .buttonStyle(.outline(.small))
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 4) {
                        ForEach(Array(pages.enumerated()), id: \.element.uuid) { index, page in
                            if let image = page.image(maxDimension: 600) {
                                Button { viewingBill = page } label: {
                                    BillPaperCard(image: image, rotation: index.isMultiple(of: 2) ? -2.2 : 1.6)
                                        .frame(width: 170, height: 220)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }
            if item.hasBill {
                HStack {
                    if let ask = item.lastCheckAskCount {
                        (ask == 0 ? Text("Last check: looks fair") : Text("Last check: \(ask) things to ask"))
                            .font(.footnote)
                            .foregroundStyle(ask == 0 ? Color.ink : Color.sindoor)
                    }
                    Spacer()
                    NavigationLink(value: LockerRoute.billCheck(item)) {
                        SindoorTag(title: item.lastCheckAskCount == nil ? "Check bill" : "Check again")
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var detailsBlock: some View {
        VStack(alignment: .leading, spacing: 4) {
            MiniLabel(text: "Details")
            InfoRow(label: "Purity", value: item.purity.longLabel)
            InfoRow(label: "Net weight", value: WeightFormat.grams(item.netWeight))
            if let gross = item.grossWeight { InfoRow(label: "Gross weight", value: WeightFormat.grams(gross)) }
            if let stone = item.stoneWeight, stone > 0 { InfoRow(label: "Stone weight", value: WeightFormat.grams(stone)) }
            if !item.stoneDetails.isEmpty { InfoRow(label: "Stones", value: item.stoneDetails) }
            if let date = item.purchaseDate { InfoRow(label: "Bought on", value: Formatters.day(date)) }
            if !item.jeweller.isEmpty { InfoRow(label: "Jeweller", value: item.jeweller) }
            if !item.billCustomerName.isEmpty { InfoRow(label: "Name on bill", value: item.billCustomerName) }
            if !item.billNumber.isEmpty { InfoRow(label: "Bill number", value: item.billNumber) }
            InfoRow(label: "HUID", value: item.huid.isEmpty ? "—" : item.huid)
        }
    }

    // MARK: Photo

    private func usePhoto(_ image: UIImage) async {
        isProcessingPhoto = true
        let result = await PhotoProcessor.process(image)
        item.photoData = result.photo
        item.cutoutData = result.cutout
        item.updatedAt = .now
        try? modelContext.save()
        isProcessingPhoto = false
        shimmerNow = false
        try? await Task.sleep(for: .milliseconds(50))
        shimmerNow = true
        savedTick += 1
    }
}

/// Full-screen view of one bill page, pinch to zoom.
struct BillViewer: View {
    let page: BillPage
    @Environment(\.dismiss) private var dismiss
    @State private var scale: CGFloat = 1

    var body: some View {
        NavigationStack {
            ScrollView([.horizontal, .vertical]) {
                if let image = UIImage(data: page.imageData) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .frame(width: UIScreen.main.bounds.width * scale)
                        .gesture(MagnifyGesture().onChanged { scale = min(max($0.magnification, 1), 4) })
                }
            }
            .background(Color.paper)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } }
            }
        }
    }
}
