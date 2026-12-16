import SwiftData

extension ModelContext {
    /// Saves, and logs instead of silently dropping the error. Returns false if the save failed.
    @discardableResult
    func saveOrLog(_ what: StaticString) -> Bool {
        do {
            try save()
            return true
        } catch {
            LockerStore.log.error("Save failed while \(what, privacy: .public): \(error.localizedDescription, privacy: .public)")
            return false
        }
    }
}
