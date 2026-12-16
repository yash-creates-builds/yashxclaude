import SwiftUI
import SwiftData

struct FamilyMembersView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \FamilyMember.sortOrder) private var members: [FamilyMember]
    @State private var adding = false
    @State private var pendingDelete: FamilyMember?

    var body: some View {
        List {
            Section {
                SectionHeader(label: "Family", title: "Whose jewellery", subtitle: "Tap a name to change it.")
                    .listRowBackground(Color.paper)
                    .listRowSeparator(.hidden)
            }
            Section {
                ForEach(members) { member in
                    MemberRow(member: member)
                }
                .onDelete { offsets in
                    guard let index = offsets.first else { return }
                    let member = members[index]
                    if member.items.isEmpty { remove(member) } else { pendingDelete = member }
                }
                .onMove(perform: move)
                Button { adding = true } label: {
                    Label("Add family member", systemImage: "plus")
                        .foregroundStyle(.sindoor)
                        .frame(minHeight: 44)
                }
            } footer: {
                Text("Removing a person keeps their jewellery — it just becomes \"not assigned\".")
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color.paper)
        .screenTitle("Family")
        .toolbar { EditButton() }
        .sheet(isPresented: $adding) {
            AddMemberSheet(nextSortOrder: (members.map(\.sortOrder).max() ?? -1) + 1, existing: members)
                .presentationDetents([.medium, .large])
        }
        .confirmationDialog("Remove this person?", isPresented: Binding(
            get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }
        ), titleVisibility: .visible, presenting: pendingDelete) { member in
            Button("Remove", role: .destructive) { remove(member) }
            Button("Cancel", role: .cancel) {}
        } message: { member in
            Text("\(member.items.count) pieces will stay in your locker as \"not assigned\".")
        }
    }

    private func remove(_ member: FamilyMember) {
        for item in member.items { item.owner = nil }
        modelContext.delete(member)
        modelContext.saveOrLog("removing a family member")
        pendingDelete = nil
    }

    private func move(_ source: IndexSet, _ destination: Int) {
        var ordered = members
        ordered.move(fromOffsets: source, toOffset: destination)
        for (index, member) in ordered.enumerated() where member.sortOrder != index { member.sortOrder = index }
        modelContext.saveOrLog("reordering family")
    }
}

private struct AddMemberSheet: View {
    let nextSortOrder: Int
    let existing: [FamilyMember]
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var relation: Relation = .other

    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var isDuplicate: Bool {
        existing.contains { $0.name.compare(trimmed, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame }
    }

    var body: some View {
        NavigationStack {
            Form {
                TextField("Name", text: $name)
                    .textContentType(.name)
                    .submitLabel(.done)
                    .onSubmit(save)
                Picker("Relation", selection: $relation) {
                    ForEach(Relation.allCases) { Text(verbatim: $0.defaultName).tag($0) }
                }
                if isDuplicate {
                    Text("Someone with this name is already in your family.")
                        .font(.footnote)
                        .foregroundStyle(.sindoor)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.paper)
            .screenTitle("Add family member")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add", action: save).disabled(trimmed.isEmpty || isDuplicate)
                }
            }
        }
    }

    private func save() {
        guard !trimmed.isEmpty, !isDuplicate else { return }
        modelContext.insert(FamilyMember(name: trimmed, relation: relation, sortOrder: nextSortOrder))
        if modelContext.saveOrLog("adding a family member") { dismiss() }
    }
}

private struct MemberRow: View {
    @Bindable var member: FamilyMember
    @State private var draftName = ""

    var body: some View {
        HStack {
            TextField("Name", text: $draftName)
                .font(JLFont.serif(20, .medium, relativeTo: .headline))
                .foregroundStyle(.ink)
                .submitLabel(.done)
                .onSubmit(commit)
            Spacer()
            Text("\(member.items.count) pieces")
                .font(.caption)
                .foregroundStyle(.inkSoft)
        }
        .frame(minHeight: 44)
        .onAppear { draftName = member.name }
        .onDisappear(perform: commit)
    }

    /// An empty name is never saved — it goes back to the old one.
    private func commit() {
        let trimmed = draftName.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { draftName = member.name; return }
        if trimmed != member.name {
            member.name = trimmed
            member.modelContext?.saveOrLog("renaming a family member")
        }
    }
}
