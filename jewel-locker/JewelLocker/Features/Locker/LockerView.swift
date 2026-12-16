import SwiftUI
import SwiftData
import JewelCore
import EntitlementService

enum LockerRoute: Hashable {
    case person(PersonFilter)
    case item(JewelItem)
    case billCheck(JewelItem)
}

/// Whose jewellery a person page shows.
enum PersonFilter: Hashable {
    case everyone
    case member(FamilyMember)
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

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 8, alignment: .top), count: 3)

    var body: some View {
        NavigationStack(path: $path) {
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
                            NavigationLink(value: LockerRoute.person(.member(member))) {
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
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Color.paper, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { add(for: nil) } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 20, weight: .light))
                            .foregroundStyle(.sindoor)
                    }
                    .accessibilityLabel(Text("Add jewellery"))
                }
            }
            .navigationDestination(for: LockerRoute.self) { route in
                switch route {
                case .person(let filter):
                    PersonLockerView(filter: filter) { owner in add(for: owner) }
                case .item(let item):
                    ItemDetailView(item: item, celebrate: item.uuid == celebrateID)
                case .billCheck(let item):
                    BillCheckView(item: item)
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
        modelContext.insert(FamilyMember(name: name, relation: .other, sortOrder: members.count))
        try? modelContext.save()
    }

    private func openSavedItem() {
        guard let item = savedItem else { return }
        savedItem = nil
        celebrateID = item.uuid
        path.append(LockerRoute.item(item))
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
                .font(JLFont.serif(15, .medium, relativeTo: .subheadline))
                .foregroundStyle(.ink)
                .lineLimit(2)
                .multilineTextAlignment(.center)
            Group {
                if pieces.isEmpty {
                    Text("No jewellery yet")
                } else {
                    (pieces.count == 1 ? Text("1 piece") : Text("\(pieces.count) pieces")) + Text(verbatim: "\n" + WeightFormat.grams(weight))
                }
            }
            .font(.system(size: 10.5))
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
                .font(.system(size: 18, weight: .light))
                .foregroundStyle(.sindoor)
                .frame(width: 48, height: 48)
                .overlay(Circle().stroke(Color.sindoor, style: StrokeStyle(lineWidth: 0.75, dash: [3, 3])))
            Text("Add member")
                .font(JLFont.serif(13, .medium, relativeTo: .footnote))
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

    private let columns = [GridItem(.flexible(), spacing: Metrics.gridSpacing, alignment: .top),
                           GridItem(.flexible(), spacing: Metrics.gridSpacing, alignment: .top)]

    private var member: FamilyMember? {
        if case .member(let member) = filter { return member }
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
                    MiniLabel(text: member.map { LocalizedStringKey($0.name) } ?? "Everyone")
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
                        HStack(spacing: 4) {
                            pieces.count == 1 ? Text("1 piece") : Text("\(pieces.count) pieces")
                            Text(verbatim: "· \(WeightFormat.grams(weight)) ·")
                            Text("worth")
                            ValueText(amount: value)
                        }
                        .font(.subheadline)
                        .foregroundStyle(.inkSoft)
                    }
                }

                if pieces.isEmpty {
                    VStack(spacing: 12) {
                        IllustrationView(illustration: .bangles).frame(width: 110, height: 110)
                        Group {
                            if let member { Text("No jewellery for \(member.name) yet") } else { Text("No jewellery yet") }
                        }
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
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Color.paper, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { onAdd(member) } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 20, weight: .light))
                        .foregroundStyle(.sindoor)
                }
                .accessibilityLabel(Text("Add jewellery"))
            }
        }
    }
}

/// Grid tile: studio photo, serif name, weight · purity, value in Sindoor, grey note, small button.
struct ItemTile: View {
    let item: JewelItem
    let rate24k: Double?
    var showOwner = false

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
                    if showOwner, let owner = item.owner {
                        Text(verbatim: owner.name).font(.caption2).foregroundStyle(.inkSoft)
                    }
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
}
