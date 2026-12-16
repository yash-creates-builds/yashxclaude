import Foundation
import CloudKit
import SwiftData
import VaultSecurity

/// Encrypted backup of the whole locker in the user's own iCloud (CloudKit private database).
///
/// The locker is turned into one archive, sealed with AES-256-GCM using a random key kept in
/// iCloud Keychain, and saved as a single "LockerBackup" record. Only the user's own devices,
/// signed in to the same Apple ID with iCloud Keychain on, can open it. We (the app maker) can't.
///
/// CloudKit schema (create once in CloudKit Console, then "Deploy to Production"):
///   Record type `LockerBackup`: `archive` (Asset), `createdAt` (Date/Time), `itemCount` (Int64)
@MainActor
enum CloudBackup {
    static let containerID = "iCloud.com.jewelchief.app"
    static let recordType = "LockerBackup"
    static let recordID = CKRecord.ID(recordName: "locker-backup")
    private static let keyAccount = "backupKey"

    enum BackupError: LocalizedError {
        case noICloud
        case noKeyOnThisDevice

        var errorDescription: String? {
            switch self {
            case .noICloud:
                String(localized: "Sign in to iCloud on this iPhone to back up your locker.")
            case .noKeyOnThisDevice:
                String(localized: "Turn on iCloud Keychain (Settings → your name → iCloud → Passwords and Keychain) to open your backup on this iPhone.")
            }
        }
    }

    struct Info {
        let date: Date
        let itemCount: Int
    }

    private static var database: CKDatabase { CKContainer(identifier: containerID).privateCloudDatabase }

    private static func ensureICloud() async throws {
        let status = try await CKContainer(identifier: containerID).accountStatus()
        guard status == .available else { throw BackupError.noICloud }
    }

    private static func key(create: Bool) throws -> Data {
        if let existing = Keychain.data(for: keyAccount, synchronizable: true) { return existing }
        guard create else { throw BackupError.noKeyOnThisDevice }
        let key = KeyedBox.newKey()
        Keychain.set(key, for: keyAccount, synchronizable: true)
        return key
    }

    /// Seals the whole locker and replaces the backup in iCloud.
    @discardableResult
    static func backUp(context: ModelContext) async throws -> Date {
        try await ensureICloud()
        let archive = try BackupArchive.make(from: context)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let sealed = try KeyedBox.seal(try encoder.encode(archive), key: try key(create: true))
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("locker-backup.bin")
        try sealed.write(to: file, options: [.atomic, .completeFileProtection])
        defer { try? FileManager.default.removeItem(at: file) }

        let record = CKRecord(recordType: recordType, recordID: recordID)
        let now = Date()
        record["archive"] = CKAsset(fileURL: file)
        record["createdAt"] = now
        record["itemCount"] = archive.items.count
        let (saved, _) = try await database.modifyRecords(saving: [record], deleting: [], savePolicy: .allKeys)
        if case .failure(let error)? = saved[recordID] { throw error }
        UserDefaults.standard.set(now.timeIntervalSince1970, forKey: SettingsKey.lastCloudBackup)
        return now
    }

    /// The backup in iCloud, if there is one.
    static func latest() async throws -> Info? {
        try await ensureICloud()
        do {
            let record = try await database.record(for: recordID)
            return Info(date: record["createdAt"] as? Date ?? .distantPast, itemCount: record["itemCount"] as? Int ?? 0)
        } catch let error as CKError where error.code == .unknownItem {
            return nil
        }
    }

    /// Adds every piece from the backup that isn't on this phone yet. Returns how many were added.
    static func restore(into context: ModelContext) async throws -> Int {
        try await ensureICloud()
        let record = try await database.record(for: recordID)
        guard let url = (record["archive"] as? CKAsset)?.fileURL else { return 0 }
        let plain = try KeyedBox.open(try Data(contentsOf: url), key: try key(create: false))
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(BackupArchive.self, from: plain).restore(into: context)
    }

    /// Removes the backup from iCloud and the key from iCloud Keychain (used by "Delete account").
    static func deleteEverything() async {
        _ = try? await database.deleteRecord(withID: recordID)
        Keychain.delete(keyAccount, synchronizable: true)
        UserDefaults.standard.removeObject(forKey: SettingsKey.lastCloudBackup)
    }
}
