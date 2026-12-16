import Foundation
import SwiftData

/// Tidies data after iCloud sync. When a second iPhone finishes onboarding before iCloud has delivered
/// the family list, both phones end up with "Me" and "Mom": this merges such duplicates.
enum SyncCleanup {
    @MainActor
    static func mergeDuplicateMembers(in context: ModelContext) {
        guard let members = try? context.fetch(FetchDescriptor<FamilyMember>(sortBy: [SortDescriptor(\.createdAt)])) else { return }
        var keeper: [String: FamilyMember] = [:]
        var changed = false
        for member in members {
            let key = "\(member.relationRaw)|\(member.name.trimmingCharacters(in: .whitespaces).lowercased())"
            if let kept = keeper[key], kept.uuid != member.uuid {
                for item in member.items { item.owner = kept }
                context.delete(member)
                changed = true
            } else if keeper[key] == nil {
                keeper[key] = member
            }
        }
        if changed {
            do { try context.save() } catch { LockerStore.log.error("Merging members failed: \(error.localizedDescription, privacy: .public)") }
        }
    }
}
