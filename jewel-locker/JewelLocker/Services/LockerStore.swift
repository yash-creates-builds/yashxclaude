import Foundation
import SwiftData
import CoreData
import OSLog

/// Opens the database. Jewellery, family members and bill pages sync through the user's own
/// iCloud (CloudKit private database) when iCloud sync is on; the value-history chart stays on this phone.
enum LockerStore {
    static let cloudContainerID = (Bundle.main.object(forInfoDictionaryKey: "LockerCloudContainer") as? String)?
        .trimmingCharacters(in: .whitespaces) ?? ""
    static let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "JewelChief", category: "store")

    /// Read once at launch. Changing it takes effect the next time the app opens.
    static var iCloudSyncEnabled: Bool {
        guard cloudKitAvailableInThisBuild else { return false }
        return UserDefaults.standard.object(forKey: SettingsKey.iCloudSync) as? Bool ?? true
    }

    /// CloudKit crashes the app (not a catchable error) when the build has no iCloud entitlement —
    /// unsigned Simulator builds and unit tests. Signed App Store / TestFlight builds always have it.
    /// CI turns it off by setting LOCKER_CLOUD_CONTAINER to an empty value.
    static var cloudKitAvailableInThisBuild: Bool {
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil { return false }
        return !cloudContainerID.isEmpty
    }

    private static var syncedModels: [any PersistentModel.Type] { [JewelItem.self, FamilyMember.self, BillPage.self] }

    static func makeContainer(inMemory: Bool = false) throws -> ModelContainer {
        let schema = Schema(versionedSchema: SchemaV1.self)
        let cloud: ModelConfiguration.CloudKitDatabase = (inMemory || !iCloudSyncEnabled) ? .none : .private(cloudContainerID)
        let locker = ModelConfiguration("Locker", schema: Schema(syncedModels),
                                        isStoredInMemoryOnly: inMemory, cloudKitDatabase: cloud)
        let history = ModelConfiguration("History", schema: Schema([ValueSnapshot.self]),
                                         isStoredInMemoryOnly: inMemory, cloudKitDatabase: .none)
        return try ModelContainer(for: schema, migrationPlan: LockerMigrationPlan.self,
                                  configurations: locker, history)
    }

    /// Opens the store; if iCloud can't be set up, falls back to on-device only rather than failing.
    static func open() -> Result<ModelContainer, Error> {
        do {
            return .success(try makeContainer())
        } catch {
            log.error("Opening the store failed: \(error.localizedDescription, privacy: .public)")
            guard iCloudSyncEnabled else { return .failure(error) }
            UserDefaults.standard.set(false, forKey: SettingsKey.iCloudSync)
            do { return .success(try makeContainer()) } catch { return .failure(error) }
        }
    }

    /// Moves a damaged database aside (kept, not deleted) so the app can start fresh.
    static func moveStoreAside() throws {
        let support = URL.applicationSupportDirectory
        let stamp = Int(Date().timeIntervalSince1970)
        let aside = support.appending(path: "Damaged-\(stamp)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: aside, withIntermediateDirectories: true)
        let files = (try? FileManager.default.contentsOfDirectory(at: support, includingPropertiesForKeys: nil)) ?? []
        for file in files where file.lastPathComponent.hasPrefix("Locker.store") || file.lastPathComponent.hasPrefix("History.store") {
            try FileManager.default.moveItem(at: file, to: aside.appending(path: file.lastPathComponent))
        }
    }

    #if DEBUG
    /// Developer step, run ONCE from Xcode (scheme argument `-initCloudKitSchema`, simulator or iPhone
    /// signed in to iCloud): creates the iCloud record types in the Development environment, which you
    /// then "Deploy Schema Changes" to Production in CloudKit Console. TestFlight/App Store builds need it.
    static func initializeCloudKitSchemaIfRequested() {
        guard ProcessInfo.processInfo.arguments.contains("-initCloudKitSchema") else { return }
        do {
            let config = ModelConfiguration("Locker", schema: Schema(syncedModels), cloudKitDatabase: .private(cloudContainerID))
            let description = NSPersistentStoreDescription(url: config.url)
            description.cloudKitContainerOptions = NSPersistentCloudKitContainerOptions(containerIdentifier: cloudContainerID)
            description.shouldAddStoreAsynchronously = false
            guard let model = NSManagedObjectModel.makeManagedObjectModel(for: syncedModels) else { return }
            let container = NSPersistentCloudKitContainer(name: "Locker", managedObjectModel: model)
            container.persistentStoreDescriptions = [description]
            var loadError: Error?
            container.loadPersistentStores { _, error in loadError = error }
            if let loadError { throw loadError }
            try container.initializeCloudKitSchema()
            for store in container.persistentStoreCoordinator.persistentStores {
                try container.persistentStoreCoordinator.remove(store)
            }
            log.notice("CloudKit schema created in Development. Now deploy it to Production in CloudKit Console.")
        } catch {
            log.error("CloudKit schema setup failed: \(error.localizedDescription, privacy: .public)")
        }
    }
    #endif
}
