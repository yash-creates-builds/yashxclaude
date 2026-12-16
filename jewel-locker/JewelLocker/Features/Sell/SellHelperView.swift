import SwiftUI
import SwiftData
import PDFKit
import JewelCore
import ValuationEngine
import EntitlementService

/// Pick pieces → see value + resale range + bills → export a proof PDF.
struct SellHelperView: View {
    @Environment(AppEnvironment.self) private var app
    @Environment(RatesStore.self) private var rates
    @Query(sort: \JewelItem.createdAt, order: .reverse) private var items: [JewelItem]
    @AppStorage(SettingsKey.deductionPercent) private var deduction = ValuationEngine.defaultDeductionPercent
    @AppStorage(SettingsKey.proofExportCount) private var exportCount = 0

    @State private var selected: Set<UUID> = []
    @State private var exported: ExportedFile?
    @State private var plusFeature: PlusFeature?
    @State private var isExporting = false

    private var chosen: [JewelItem] { items.filter { selected.contains($0.uuid) } }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    SectionHeader(label: "Sell or exchange", title: "Ready proof, in one tap",
                                  subtitle: "Choose the pieces you're taking to the jeweller. We'll show a fair value and make a PDF with the original bills.")
                    if items.isEmpty {
                        EmptyStateView(illustration: .ringBox, title: "No pieces yet",
                                       message: "Add jewellery to your locker first.")
                    } else {
                        if !rates.hasRate { RatesTicker() }
                        VStack(spacing: 0) {
                            ForEach(items) { item in
                                SelectableRow(item: item, rate24k: rates.rate24k, isSelected: selected.contains(item.uuid)) {
                                    if selected.contains(item.uuid) { selected.remove(item.uuid) } else { selected.insert(item.uuid) }
                                }
                                HairlineDivider()
                            }
                        }
                    }
                }
                .pageStyle()
                .padding(.top, 8)
                .padding(.bottom, chosen.isEmpty ? 40 : 230)
            }
            .background(Color.paper)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Color.paper, for: .navigationBar)
            .toolbar {
                if !items.isEmpty {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            withAnimation(Motion.standard) {
                                selected = selected.count == items.count ? [] : Set(items.map(\.uuid))
                            }
                        } label: {
                            selected.count == items.count ? Text("Clear") : Text("Select all")
                        }
                    }
                }
            }
            .safeAreaInset(edge: .bottom) {
                if !chosen.isEmpty { summaryPanel.transition(.move(edge: .bottom).combined(with: .opacity)) }
            }
            .animation(Motion.standard, value: chosen.isEmpty)
            .sensoryFeedback(.selection, trigger: selected)
            .sheet(item: $exported) { file in ProofPreview(file: file) }
            .sheet(item: $plusFeature) { feature in PlusInfoSheet(feature: feature) }
        }
    }

    private var summaryPanel: some View {
        let values = chosen.compactMap { $0.value(rate24k: rates.rate24k) }
        let total = values.reduce(0, +)
        let range = ValuationEngine.resaleRange(value: total, deductionPercent: deduction)
        let billCount = chosen.filter { !$0.billPages.isEmpty }.count
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("\(chosen.count) selected")
                    .font(JLFont.serif(15, .medium, italic: true, relativeTo: .caption))
                    .textCase(.uppercase)
                    .tracking(1.6)
                    .opacity(0.85)
                Spacer()
                Text("\(billCount) with bills").font(.caption).opacity(0.85)
            }
            ValueText(amount: rates.hasRate ? total : nil)
                .font(JLFont.value(40))
            HStack(spacing: 6) {
                Text("Expect about")
                ValueText(amount: rates.hasRate ? range.lowerBound : nil, style: .compact)
                Text(verbatim: "–")
                ValueText(amount: rates.hasRate ? range.upperBound : nil, style: .compact)
                Text("after deduction")
            }
            .font(.subheadline)
            HStack(spacing: 10) {
                Button { export(.proof) } label: {
                    Label("Proof PDF", systemImage: "doc.richtext")
                }
                .buttonStyle(InverseButtonStyle())
                Button { export(.insurance) } label: {
                    Label("Insurance report", systemImage: "shield.lefthalf.filled")
                }
                .buttonStyle(InverseOutlineButtonStyle())
            }
            .disabled(isExporting || !rates.hasRate)
            .padding(.top, 4)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, Metrics.gutter)
        .padding(.vertical, 18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.sindoor.ignoresSafeArea(edges: .bottom))
    }

    @MainActor
    private func export(_ kind: ProofKind) {
        let gate = app.gate
        if kind == .insurance && !gate.isUnlocked(.insuranceReport) { plusFeature = .insuranceReport; return }
        if !gate.canExportProof(exportedSoFar: exportCount) { plusFeature = .unlimitedProofPDFs; return }
        guard let rate = rates.rate24k else { return }
        isExporting = true
        do {
            let url = try ProofBuilder.makePDF(kind: kind, items: chosen, rate24k: rate, deduction: deduction,
                                               snapshot: rates.snapshot)
            exportCount += 1
            exported = ExportedFile(url: url)
        } catch {
            exported = nil
        }
        isExporting = false
    }
}

struct ExportedFile: Identifiable {
    let url: URL
    var id: URL { url }
}

extension PlusFeature: Identifiable {
    public var id: String { rawValue }
}

struct SelectableRow: View {
    let item: JewelItem
    let rate24k: Double?
    let isSelected: Bool
    let toggle: () -> Void

    var body: some View {
        Button(action: toggle) {
            HStack(spacing: 14) {
                Image(systemName: isSelected ? "checkmark.square.fill" : "square")
                    .font(.system(size: 22, weight: .light))
                    .foregroundStyle(.sindoor)
                StudioTile(cutout: item.cutoutImage(maxDimension: 200), photo: item.photoImage(maxDimension: 200),
                           tileIndex: item.tileIndex, placeholder: item.type.illustration)
                    .frame(width: 58, height: 58)
                VStack(alignment: .leading, spacing: 3) {
                    Text(item.name)
                        .font(JLFont.serif(19, .medium, relativeTo: .headline))
                        .foregroundStyle(.ink)
                        .lineLimit(1)
                    Text(verbatim: item.weightPurityLine + (item.billPages.isEmpty ? "" : " · " + String(localized: "bill saved")))
                        .font(.caption)
                        .foregroundStyle(.inkSoft)
                }
                Spacer()
                ValueText(amount: item.value(rate24k: rate24k), style: .compact)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.sindoor)
            }
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// White button on the Sindoor panel.
struct InverseButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(.subheadline, weight: .semibold))
            .foregroundStyle(.sindoor)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(RoundedRectangle(cornerRadius: Metrics.corner).fill(Color.white))
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

struct InverseOutlineButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(.subheadline, weight: .medium))
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .overlay(RoundedRectangle(cornerRadius: Metrics.corner).stroke(Color.white, lineWidth: 0.75))
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

/// PDF preview + share.
struct ProofPreview: View {
    let file: ExportedFile
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            PDFKitView(url: file.url)
                .background(Color.paper)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } }
                    ToolbarItem(placement: .topBarTrailing) {
                        ShareLink(item: file.url) { Label("Share", systemImage: "square.and.arrow.up") }
                    }
                }
        }
    }
}

struct PDFKitView: UIViewRepresentable {
    let url: URL

    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.backgroundColor = .clear
        view.document = PDFDocument(url: url)
        return view
    }

    func updateUIView(_ uiView: PDFView, context: Context) {}
}
