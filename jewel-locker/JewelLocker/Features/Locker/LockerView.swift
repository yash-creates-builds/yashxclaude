import SwiftUI
import SwiftData
import JewelCore
import EntitlementService

/// Navigation uses saved-data IDs, never live objects, so deleting a piece or a person while its
/// page is open (or arriving deleted from iCloud) can't crash the navigation stack.
enum LockerRoute: Hashable {
    case person(PersonFilter)
    case item(PersistentIdentifier)
    case billCheck(PersistentIdentifier)
}

/// Whose jewellery a person page shows.
enum PersonFilter: Hashable {
    case everyone
    case member(PersistentIdentifier)
}

/// Resolves a route ID with a live query: if the piece is deleted, this shows a note instead of crashing.
struct ItemRoute<Content: View>: View {
    @Query private var matches: [JewelItem]
    private let content: (JewelItem) -> Content

    init(id: PersistentIdentifier, @ViewBuilder content: @escaping (JewelItem) -> Content) {
        _matches = Query(filter: #Predicate<JewelItem> { $0.persistentModelID == id })
        self.content = content
    }

    var body: some View {
        if let item = matches.first {
            content(item)
        } else {
            ContentUnavailableView("This piece is no longer in your locker", systemImage: "tray")
                .background(Color.paper)
        }
    }
}

/// Locker home: one box per family member (3 across), plus "All" and "Add member".
/// Tapping a box opens that person's jewellery.
struct LockerView: View {
    @Environment(AppEnvironment.self) private var app
    @Environment(RatesStore.self) private var rates
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \JewelItem.createdAt, order: .reverse) private var items: [JewelItem]
    @Query(sort: \FamilyMember.sortOrder) private var members: [FamilyMember]

    @State private var path = NavigationPath()
    @State private var showAdd = false
    @State private var addOwner: FamilyMember?
    @State private var showLimit = false
    @State private var savedItem: JewelItem?
    @State private var celebrateID: UUID?
    @State private var addingPerson = false
    @State private var newPersonName = ""
    @Environment(\.dynamicTypeSize) private var typeSize

    /// 3 boxes across; fewer when the text is very large so names and values still fit.
    private var columns: [GridItem] {
        let count = typeSize.isAccessibilitySize ? 1 : (typeSize >= .xxLarge ? 2 : 3)
        return Array(repeating: GridItem(.flexible(), spacing: 8, alignment: .top), count: count)
    }

    var body: some View {
        NavigationStack(path: $path) {
            lockerContent
        }
        .task {
            // App Store screenshots only (Debug builds launched with -JCDemo).
            guard DemoMode.isOn, path.isEmpty else { return }
            for route in DemoMode.lockerPath(items: items, members: members) { path.append(route) }
        }
    }

    @ViewBuilder private var lockerContent: some View {
        Group {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    SectionHeader(label: "My locker", title: "Your jewellery")
                    RatesTicker()
                    LazyVGrid(columns: columns, spacing: 8) {
                        NavigationLink(value: LockerRoute.person(.everyone)) {
                            PersonBox(title: String(localized: "All"), avatar: .group, pieces: items, rate24k: rates.rate24k,
                                      highlighted: true)
                        }
                        .buttonStyle(.plain)
                        ForEach(members) { member in
                            NavigationLink(value: LockerRoute.person(.member(member.persistentModelID))) {
                                PersonBox(title: member.name, avatar: AvatarView.kind(for: member.relation),
                                          pieces: items.filter { $0.owner?.uuid == member.uuid }, rate24k: rates.rate24k)
                            }
                            .buttonStyle(.plain)
                        }
                        Button { addingPerson = true } label: { AddPersonBox() }
                            .buttonStyle(.plain)
                    }
                    if items.isEmpty {
                        EmptyStateView(
                            illustration: .necklace,
                            title: "Your locker is empty",
                            message: "Snap a jewellery bill, or add a piece you inherited. It takes under a minute.",
                            actionTitle: "Add jewellery",
                            action: { add(for: nil) }
                        )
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
            .screenTitle("Locker")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { add(for: nil) } label: {
                        Image(systemName: "plus")
                            .font(.title3.weight(.light))
                            .foregroundStyle(.sindoor)
                    }
                    .accessibilityLabel(Text("Add jewellery"))
                }
            }
            .navigationDestination(for: LockerRoute.self) { route in
                switch route {
                case .person(let filter):
                    PersonLockerView(filter: filter) { owner in add(for: owner) }
                case .item(let id):
                    ItemRoute(id: id) { item in ItemDetailView(item: item, celebrate: item.uuid == celebrateID) }
                case .billCheck(let id):
                    ItemRoute(id: id) { item in BillCheckView(item: item) }
                }
            }
            .sheet(isPresented: $showAdd, onDismiss: openSavedItem) {
                AddItemFlow(presetOwner: addOwner) { item in savedItem = item }
            }
            .onChange(of: path.count) { _, count in
                // Play the "just saved" shimmer only once.
                if count == 0 { celebrateID = nil }
            }
            .sheet(isPresented: $showLimit) {
                PlusInfoSheet(feature: .unlimitedItems)
            }
            .alert("Add a family member", isPresented: $addingPerson) {
                TextField("Name", text: $newPersonName)
                Button("Add") { addPerson() }
                Button("Cancel", role: .cancel) { newPersonName = "" }
            }
        }
    }

    private func add(for owner: FamilyMember?) {
        if app.gate.canAddItem(currentCount: items.count) {
            addOwner = owner
            showAdd = true
        } else {
            showLimit = true
        }
    }

    private func addPerson() {
        let name = newPersonName.trimmingCharacters(in: .whitespacesAndNewlines)
        newPersonName = ""
        guard !name.isEmpty else { return }
        modelContext.insert(FamilyMember(name: name, relation: .other, sortOrder: (members.map(\.sortOrder).max() ?? -1) + 1))
        modelContext.saveOrLog("adding a family member")
    }

    private func openSavedItem() {
        guard let item = savedItem else { return }
        savedItem = nil
        celebrateID = item.uuid
        path.append(LockerRoute.item(item.persistentModelID))
    }
}

/// One family member's box: avatar, name, pieces · weight, value today.
struct PersonBox: View {
    let title: String
    let avatar: AvatarView.Kind
    let pieces: [JewelItem]
    let rate24k: Double?
    var highlighted = false

    private var weight: Double { pieces.reduce(0) { $0 + $1.netWeight } }
    private var value: Double? {
        guard let rate24k else { return nil }
        return pieces.reduce(0) { $0 + ($1.value(rate24k: rate24k) ?? 0) }
    }

    var body: some View {
        VStack(spacing: 3) {
            AvatarView(kind: avatar, size: 48, highlighted: highlighted)
                .padding(.bottom, 6)
            Text(verbatim: title)
                .font(JLFont.serif(16, .medium, relativeTo: .subheadline))
                .foregroundStyle(.ink)
                .lineLimit(3)
                .multilineTextAlignment(.center)
            Group {
                if pieces.isEmpty {
                    Text("No jewellery yet")
                } else {
                    Text("\(pieces.count) pieces") + Text(verbatim: "\n" + WeightFormat.grams(weight))
                }
            }
            .font(.caption)
            .foregroundStyle(.inkSoft)
            .multilineTextAlignment(.center)
            Spacer(minLength: 6)
            if !pieces.isEmpty {
                ValueText(amount: value, style: .compact)
                    .font(JLFont.serif(14.5, .medium, relativeTo: .footnote))
                    .foregroundStyle(.sindoor)
            }
        }
        .padding(.horizontal, 6)
        .padding(.top, 12)
        .padding(.bottom, 10)
        .frame(maxWidth: .infinity, minHeight: 150)
        .background(RoundedRectangle(cornerRadius: Metrics.corner).fill(highlighted ? Color.tileSky : Color.paper))
        .overlay(RoundedRectangle(cornerRadius: Metrics.corner).stroke(Color.goldHairline, lineWidth: 0.75))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

struct AddPersonBox: View {
    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "plus")
                .font(.body.weight(.light))
                .foregroundStyle(.sindoor)
                .frame(width: 48, height: 48)
                .overlay(Circle().stroke(Color.sindoor, style: StrokeStyle(lineWidth: 0.75, dash: [3, 3])))
            Text("Add member")
                .font(JLFont.serif(15, .medium, relativeTo: .footnote))
                .foregroundStyle(.sindoor)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, minHeight: 150)
        .overlay(RoundedRectangle(cornerRadius: Metrics.corner)
            .stroke(Color.sindoor, style: StrokeStyle(lineWidth: 0.75, dash: [4, 3])))
        .contentShape(Rectangle())
    }
}

/// One person's jewellery (or everyone's): summary line + 2-column grid of pieces.
struct PersonLockerView: View {
    let filter: PersonFilter
    var onAdd: (FamilyMember?) -> Void
    @Environment(RatesStore.self) private var rates
    @Query(sort: \JewelItem.createdAt, order: .reverse) private var items: [JewelItem]
    @Query private var allMembers: [FamilyMember]

    private let columns = [GridItem(.flexible(), spacing: Metrics.gridSpacing, alignment: .top),
                           GridItem(.flexible(), spacing: Metrics.gridSpacing, alignment: .top)]

    @AppStorage(SettingsKey.hideValues) private var hideValues = false

    private func valueString(_ value: Double?) -> String {
        guard let value else { return "₹ —" }
        return hideValues ? "₹ • • • •" : IndianMoney.full(value)
    }

    /// nil = everyone (or the person was deleted meanwhile, which falls back safely).
    private var member: FamilyMember? {
        if case .member(let id) = filter { return allMembers.first { $0.persistentModelID == id } }
        return nil
    }

    private var pieces: [JewelItem] {
        guard let member else { return items }
        return items.filter { $0.owner?.uuid == member.uuid }
    }

    var body: some View {
        let pieces = pieces
        let weight = pieces.reduce(0) { $0 + $1.netWeight }
        let value = rates.rate24k.map { rate in pieces.reduce(0) { $0 + ($1.value(rate24k: rate) ?? 0) } }
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 10) {
                    if let member { MiniLabel(verbatim: member.name) } else { MiniLabel(text: "Everyone") }
                    Group {
                        if let member {
                            member.relation == .me ? Text("My jewellery") : Text("\(member.name)'s jewellery")
                        } else {
                            Text("All jewellery")
                        }
                    }
                    .font(JLFont.serif(32, .regular, relativeTo: .largeTitle))
                    .foregroundStyle(.ink)
                    if !pieces.isEmpty {
                        // One sentence per language (word order differs in Hindi and Gujarati).
                        Text("\(pieces.count) pieces · \(WeightFormat.grams(weight)) · worth \(valueString(value))")
                            .font(.subheadline)
                            .foregroundStyle(.inkSoft)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                if pieces.isEmpty {
                    VStack(spacing: 12) {
                        IllustrationView(illustration: .bangles).frame(width: 110, height: 110)
                        Group {
                            if let member { Text("No jewellery for \(member.name) yet") } else { Text("No jewellery yet") }
                        }
                            .accessibilityAddTraits(.isHeader)
                            .font(JLFont.serif(22, .regular, relativeTo: .title3))
                            .foregroundStyle(.ink)
                            .multilineTextAlignment(.center)
                        Text("Scan a bill or add a piece, and it will be filed here.")
                            .font(.subheadline)
                            .foregroundStyle(.inkSoft)
                            .multilineTextAlignment(.center)
                        Button("Add jewellery") { onAdd(member) }
                            .buttonStyle(.sindoor(.large))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 20)
                } else {
                    LazyVGrid(columns: columns, spacing: 28) {
                        ForEach(pieces) { item in
                            ItemTile(item: item, rate24k: rates.rate24k, showOwner: member == nil)
                        }
                    }
                }
            }
            .pageStyle()
            .padding(.top, 8)
            .padding(.bottom, 40)
        }
        .background(Color.paper)
        .screenTitle(verbatim: member?.name ?? String(localized: "All jewellery"))
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { onAdd(member) } label: {
                    Image(systemName: "plus")
                        .font(.title3.weight(.light))
                        .foregroundStyle(.sindoor)
                }
                .accessibilityLabel(Text("Add jewellery"))
            }
        }
    }
}

/// Grid tile: studio photo, serif name, weight · purity, value in Sindoor, small button.
/// The whole tile is one link (one VoiceOver element); "Check bill" is a separate link only when it goes elsewhere.
struct ItemTile: View {
    let item: JewelItem
    let rate24k: Double?
    var showOwner = false

    private var needsCheck: Bool { item.hasBill && item.lastCheckAskCount == nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            NavigationLink(value: LockerRoute.item(item.persistentModelID)) {
                VStack(alignment: .leading, spacing: 6) {
                    ItemStudioTile(item: item, maxDimension: 600)
                        .padding(.bottom, 4)
                    Text(verbatim: item.name)
                        .font(JLFont.serif(19, .medium, relativeTo: .headline))
                        .foregroundStyle(.ink)
                        .lineLimit(3)
                        .multilineTextAlignment(.leading)
                    Text(verbatim: item.weightPurityLine)
                        .font(.caption)
                        .foregroundStyle(.ink.opacity(0.8))
                    ValueText(amount: item.value(rate24k: rate24k))
                        .font(JLFont.serif(18, .medium, relativeTo: .subheadline))
                        .foregroundStyle(.sindoor)
                    if showOwner, let owner = item.owner {
                        Text(verbatim: owner.name).font(.caption).foregroundStyle(.inkSoft)
                    }
                    if !needsCheck {
                        SindoorTag(title: "View").accessibilityHidden(true)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)

            if needsCheck {
                NavigationLink(value: LockerRoute.billCheck(item.persistentModelID)) { SindoorTag(title: "Check bill") }
                    .buttonStyle(.plain)
            }
        }
    }
}
