import SwiftUI
import SwiftData

struct FamilyMembersView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \FamilyMember.sortOrder) private var members: [FamilyMember]
    @State private var adding = false
    @State private var newName = ""
    @State private var newRelation: Relation = .other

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
                .onDelete(perform: delete)
                .onMove(perform: move)
                Button { adding = true } label: {
                    Label("Add family member", systemImage: "plus").foregroundStyle(.sindoor)
                }
            } footer: {
                Text("Removing a person keeps their jewellery — it just becomes \"not assigned\".")
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color.paper)
        .toolbar { EditButton() }
        .alert("Add a family member", isPresented: $adding) {
            TextField("Name", text: $newName)
            Button("Add") { add() }
            Button("Cancel", role: .cancel) { newName = "" }
        }
    }

    private func add() {
        let name = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        newName = ""
        guard !name.isEmpty else { return }
        modelContext.insert(FamilyMember(name: name, relation: .other, sortOrder: members.count))
        try? modelContext.save()
    }

    private func delete(_ offsets: IndexSet) {
        for index in offsets { modelContext.delete(members[index]) }
        try? modelContext.save()
    }

    private func move(_ source: IndexSet, _ destination: Int) {
        var ordered = members
        ordered.move(fromOffsets: source, toOffset: destination)
        for (index, member) in ordered.enumerated() { member.sortOrder = index }
        try? modelContext.save()
    }
}

private struct MemberRow: View {
    @Bindable var member: FamilyMember

    var body: some View {
        HStack {
            TextField("Name", text: $member.name)
                .font(JLFont.serif(20, .medium, relativeTo: .headline))
                .foregroundStyle(.ink)
            Spacer()
            Text("\(member.items.count) pieces")
                .font(.caption)
                .foregroundStyle(.inkSoft)
        }
    }
}
