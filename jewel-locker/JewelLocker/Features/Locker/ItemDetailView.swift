import SwiftUI
import SwiftData
import PhotosUI
import JewelCore
import ValuationEngine
import PhotoStudio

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
    @State private var photoError = false
    @State private var isRemoving = false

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
                        Text(verbatim: item.notes).font(.body).foregroundStyle(.ink)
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
        .screenTitle(verbatim: item.name)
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
            Button("Remove", role: .destructive) { remove() }
        } message: {
            Text("Its photos and bill will be deleted from this phone.")
        }
        .onChange(of: pickerItem) { _, newValue in
            guard let newValue else { return }
            Task {
                if let data = try? await newValue.loadTransferable(type: Data.self),
                   let image = await Task.detached(operation: { ImageTools.thumbnail(from: data, maxDimension: 2400) }).value {
                    await usePhoto(image)
                } else {
                    photoError = true
                }
                pickerItem = nil
            }
        }
        .onAppear {
            if celebrate { shimmerNow = true; savedTick += 1 }
        }
        .sensoryFeedback(.success, trigger: savedTick)
        .alert("Couldn't use that photo", isPresented: $photoError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Please try another photo.")
        }
    }

    /// Leave the screen first, then delete — a deleted piece must never be drawn again.
    private func remove() {
        guard !isRemoving else { return }
        isRemoving = true
        let context = modelContext
        let target = item
        dismiss()
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(450))
            context.delete(target)
            context.saveOrLog("removing a piece")
        }
    }

    // MARK: Sections

    private var hero: some View {
        ItemStudioTile(item: item, maxDimension: 1200, shimmer: shimmerNow)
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
                        .font(.body.weight(.light))
                        .foregroundStyle(.sindoor)
                        .frame(width: 44, height: 44)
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
            MiniLabel(verbatim: item.type.localizedName)
            Text(verbatim: item.name)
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
                            Button { viewingBill = page } label: {
                                BillPageThumbnail(page: page, rotation: index.isMultiple(of: 2) ? -2.2 : 1.6,
                                                  label: Text("Bill page \(index + 1) of \(pages.count)"))
                                    .frame(width: 170, height: 220)
                            }
                            .buttonStyle(.plain)
                            .accessibilityHint(Text("Opens the bill full screen"))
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
                    NavigationLink(value: LockerRoute.billCheck(item.persistentModelID)) {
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
        modelContext.saveOrLog("saving a photo")
        isProcessingPhoto = false
        shimmerNow = false
        try? await Task.sleep(for: .milliseconds(50))
        shimmerNow = true
        savedTick += 1
    }
}

/// Full-screen view of one bill page: pinch or double-tap to zoom (a real zooming scroll view).
struct BillViewer: View {
    let page: BillPage
    @Environment(\.dismiss) private var dismiss
    @State private var image: UIImage?

    var body: some View {
        NavigationStack {
            Group {
                if let image {
                    ZoomableImage(image: image)
                        .accessibilityLabel(Text("Bill photo"))
                } else {
                    ProgressView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.paper)
            .navigationTitle("Bill")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .task(id: page.uuid) {
            image = await ImageCache.shared.image(for: page.imageData, key: "bill-full-\(page.uuid.uuidString)", maxDimension: 2400)
        }
    }
}

/// UIScrollView-backed zoom: keeps the zoom level between pinches, double-tap toggles 1× / 2.5×.
struct ZoomableImage: UIViewRepresentable {
    let image: UIImage

    func makeUIView(context: Context) -> UIScrollView {
        let scroll = UIScrollView()
        scroll.minimumZoomScale = 1
        scroll.maximumZoomScale = 5
        scroll.delegate = context.coordinator
        scroll.showsHorizontalScrollIndicator = false
        scroll.showsVerticalScrollIndicator = false
        let imageView = UIImageView(image: image)
        imageView.contentMode = .scaleAspectFit
        imageView.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(imageView)
        NSLayoutConstraint.activate([
            imageView.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor),
            imageView.heightAnchor.constraint(equalTo: scroll.frameLayoutGuide.heightAnchor),
            imageView.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor),
            imageView.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor),
            imageView.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
            imageView.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor),
        ])
        context.coordinator.imageView = imageView
        let doubleTap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.doubleTapped(_:)))
        doubleTap.numberOfTapsRequired = 2
        scroll.addGestureRecognizer(doubleTap)
        return scroll
    }

    func updateUIView(_ scroll: UIScrollView, context: Context) {
        context.coordinator.imageView?.image = image
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator: NSObject, UIScrollViewDelegate {
        weak var imageView: UIImageView?

        func viewForZooming(in scrollView: UIScrollView) -> UIView? { imageView }

        @objc func doubleTapped(_ gesture: UITapGestureRecognizer) {
            guard let scroll = gesture.view as? UIScrollView else { return }
            if scroll.zoomScale > 1 {
                scroll.setZoomScale(1, animated: true)
            } else {
                let point = gesture.location(in: imageView)
                let size = CGSize(width: scroll.bounds.width / 2.5, height: scroll.bounds.height / 2.5)
                scroll.zoom(to: CGRect(origin: CGPoint(x: point.x - size.width / 2, y: point.y - size.height / 2), size: size), animated: true)
            }
        }
    }
}
