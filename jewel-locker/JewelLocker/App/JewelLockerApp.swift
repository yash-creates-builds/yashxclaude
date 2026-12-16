import SwiftUI
import SwiftData
import VaultSecurity

@main
struct JewelLockerApp: App {
    @State private var environment = AppEnvironment()
    private let container: ModelContainer

    init() {
        // iOS Data Protection on the storage folder before the database opens.
        FileProtection.protectApplicationSupport()
        do {
            container = try ModelContainer(for: JewelItem.self, FamilyMember.self, BillPage.self, ValueSnapshot.self)
        } catch {
            fatalError("Could not open the locker database: \(error)")
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(environment)
                .environment(environment.rates)
                .environment(environment.account)
                .tint(.sindoor)
        }
        .modelContainer(container)
    }
}
