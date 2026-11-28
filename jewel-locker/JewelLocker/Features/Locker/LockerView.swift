import SwiftUI
import SwiftData
import JewelCore
import EntitlementService

enum LockerRoute: Hashable {
    case item(JewelItem)
    case billCheck(JewelItem)
}

struct LockerView: View {
    @Environment(AppEnvironment.self) private var app
    @Environment(RatesStore.self) private var rates
    @Query(sort: \JewelItem.createdAt, order: .reverse) private var items: [JewelItem]
    @Query(sort: \FamilyMember.sortOrder) private var members: [FamilyMember]

    @State private var path = NavigationPath()
    @State private var ownerFilter: UUID?
    @State private var showAdd = false
    @State private var showLimit = false
    @State private var savedItem: JewelItem?
    @State private var celebrateID: UUID?

    private let columns = [GridItem(.flexible(), spacing: Metrics.gridSpacing, alignment: .top),
                           GridItem(.flexible(), spacing: Metrics.gridSpacing, alignment: .top)]

    private var filtered: [JewelItem] {
        guard let ownerFilter else { return items }
        return items.filter { $0.owner?.uuid == ownerFilter }
    }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    SectionHeader(label: "My locker", title: "Your jewellery")
                    RateStrip()
                    if members.count > 1 && !items.isEmpty { ownerChips }
                    if items.isEmpty {
                        EmptyStateView(
                            illustration: .necklace,
                            title: "Your locker is empty",
                            message: "Snap a jewellery bill, or add a piece you inherited. It takes under a minute.",
                            actionTitle: "Add jewellery",
                            action: add
                        )
                    } else {
                        LazyVGrid(columns: columns, spacing: 28) {
                            ForEach(filtered) { item in
                                ItemTile(item: item, rate24k: rates.rate24k)
                            }
                        }
                        .animation(Motion.standard, value: ownerFilter)
                    }
                    if let remaining = app.gate.remainingFreeItems(currentCount: items.count) {
                        Text("\(remaining) free places left in your locker")
                            .font(.footnote)
                            .foregroundStyle(.inkSoft)
                    }
                }
                .pageStyle()
                .padding(.top, 8)
                .padding(.bottom, 40)
            }
            .background(Color.paper)
            .refreshable { await rates.refresh(force: true) }
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Color.paper, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(action: add) {
                        Image(systemName: "plus")
                            .font(.system(size: 20, weight: .light))
                            .foregroundStyle(.sindoor)
                    }
                    .accessibilityLabel(Text("Add jewellery"))
                }
            }
            .navigationDestination(for: LockerRoute.self) { route in
                switch route {
                case .item(let item):
                    ItemDetailView(item: item, celebrate: item.uuid == celebrateID)
                case .billCheck(let item):
                    BillCheckView(item: item)
                }
            }
            .sheet(isPresented: $showAdd, onDismiss: openSavedItem) {
                AddItemFlow { item in savedItem = item }
            }
            .onChange(of: path.count) { _, count in
                // Play the "just saved" shimmer only once.
                if count == 0 { celebrateID = nil }
            }
            .sheet(isPresented: $showLimit) {
                PlusInfoSheet(feature: .unlimitedItems)
            }
        }
    }

    private var ownerChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Chip(title: String(localized: "Everyone"), isSelected: ownerFilter == nil) { ownerFilter = nil }
                ForEach(members) { member in
                    Chip(title: member.name, isSelected: ownerFilter == member.uuid) { ownerFilter = member.uuid }
                }
            }
        }
    }

    private func add() {
        if app.gate.canAddItem(currentCount: items.count) {
            showAdd = true
        } else {
            showLimit = true
        }
    }

    private func openSavedItem() {
        guard let item = savedItem else { return }
        savedItem = nil
        celebrateID = item.uuid
        path.append(LockerRoute.item(item))
    }
}

/// Grid tile: studio photo, serif name, weight · purity, value in Sindoor, grey note, small button.
struct ItemTile: View {
    let item: JewelItem
    let rate24k: Double?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            NavigationLink(value: LockerRoute.item(item)) {
                VStack(alignment: .leading, spacing: 6) {
                    StudioTile(cutout: item.cutoutImage(), photo: item.photoImage(), tileIndex: item.tileIndex,
                               placeholder: item.type.illustration)
                        .padding(.bottom, 4)
                    Text(item.name)
                        .font(JLFont.serif(19, .medium, relativeTo: .headline))
                        .foregroundStyle(.ink)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    Text(verbatim: item.weightPurityLine)
                        .font(.caption)
                        .foregroundStyle(.ink.opacity(0.8))
                    ValueText(amount: item.value(rate24k: rate24k))
                        .font(JLFont.serif(18, .medium, relativeTo: .subheadline))
                        .foregroundStyle(.sindoor)
                    Text(verbatim: note)
                        .font(.caption2)
                        .foregroundStyle(.inkSoft)
                        .lineLimit(1)
                }
            }
            .buttonStyle(.plain)

            if item.hasBill && item.lastCheckAskCount == nil {
                NavigationLink(value: LockerRoute.billCheck(item)) { SindoorTag(title: "Check bill") }
                    .buttonStyle(.plain)
            } else {
                NavigationLink(value: LockerRoute.item(item)) { SindoorTag(title: "View") }
                    .buttonStyle(.plain)
            }
        }
        .accessibilityElement(children: .contain)
    }

    private var note: String {
        var parts: [String] = []
        if let owner = item.owner { parts.append(owner.name) }
        switch (item.hasBill, item.lastCheckAskCount) {
        case (false, _): parts.append(String(localized: "No bill"))
        case (true, nil): parts.append(String(localized: "Bill not checked"))
        case (true, .some(0)): parts.append(String(localized: "Bill looks fair"))
        case (true, .some(let n)): parts.append(String(localized: "\(n) to ask"))
        }
        return parts.joined(separator: " · ")
    }
}

/// One-line gold rate strip with a quick way to set "My jeweller's rate today".
struct RateStrip: View {
    @Environment(RatesStore.self) private var rates
    @State private var showManual = false

    var body: some View {
        Button { showManual = true } label: {
            HStack(spacing: 10) {
                Image(systemName: "circle.hexagongrid")
                    .font(.system(size: 15, weight: .light))
                    .foregroundStyle(.sindoor)
                if let r = rates.snapshot.rates {
                    Text(verbatim: "22K \(IndianMoney.full(r.displayRate(for: .k22)))/g")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.ink)
                    Text(verbatim: Formatters.rateSourceLine(rates.snapshot))
                        .font(.caption)
                        .foregroundStyle(.inkSoft)
                        .lineLimit(1)
                } else {
                    Text("Add today's gold rate to see values")
                        .font(.subheadline)
                        .foregroundStyle(.ink)
                }
                Spacer(minLength: 0)
                if rates.isRefreshing { ProgressView().controlSize(.small) }
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .light))
                    .foregroundStyle(.inkSoft)
            }
            .padding(.vertical, 10)
            .overlay(alignment: .bottom) { HairlineDivider() }
        }
        .buttonStyle(.plain)
        .sheet(isPresented: $showManual) { ManualRateSheet() }
        if rates.snapshot.warnings.contains(.offline) || rates.snapshot.warnings.contains(.stale) {
            Label("Offline — showing your last saved rate. Values may be out of date.", systemImage: "wifi.slash")
                .font(.caption)
                .foregroundStyle(.sindoor)
        }
    }
}
