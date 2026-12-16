#if canImport(Security) && !os(Linux)
import Foundation
import Security

/// Tiny Keychain wrapper. `synchronizable` items travel with the user's iCloud Keychain to their other devices.
///
/// Accessibility: device-only items use `AfterFirstUnlockThisDeviceOnly` (never leave this phone, not in
/// backups restored to other devices); synchronizable items must use `AfterFirstUnlock` (iCloud Keychain
/// cannot sync `…ThisDeviceOnly` items).
public enum Keychain {
    public struct KeychainError: Error, Equatable, CustomStringConvertible {
        public let status: OSStatus
        public var description: String {
            (SecCopyErrorMessageString(status, nil) as String?) ?? "Keychain error \(status)"
        }
    }

    /// Service name: the app's bundle identifier (falls back to the historic name in tests / tools).
    public static let service: String = Bundle.main.bundleIdentifier ?? "com.jewelchief.app"

    private static func query(_ account: String, synchronizable: Bool) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecAttrSynchronizable as String: synchronizable ? kCFBooleanTrue as Any : kCFBooleanFalse as Any,
        ]
    }

    private static func accessibility(synchronizable: Bool) -> CFString {
        synchronizable ? kSecAttrAccessibleAfterFirstUnlock : kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
    }

    /// Saves (updates in place, or adds) the value. Throws `KeychainError` with the OSStatus on failure —
    /// the previous value is never deleted first, so a failed write can't lose it.
    public static func set(_ data: Data, for account: String, synchronizable: Bool = false) throws {
        let base = query(account, synchronizable: synchronizable)
        let attributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: accessibility(synchronizable: synchronizable),
        ]
        let updateStatus = SecItemUpdate(base as CFDictionary, attributes as CFDictionary)
        switch updateStatus {
        case errSecSuccess:
            return
        case errSecItemNotFound:
            var add = base
            add.merge(attributes) { _, new in new }
            let addStatus = SecItemAdd(add as CFDictionary, nil)
            guard addStatus == errSecSuccess else { throw KeychainError(status: addStatus) }
        default:
            throw KeychainError(status: updateStatus)
        }
    }

    public static func set(_ string: String, for account: String, synchronizable: Bool = false) throws {
        try set(Data(string.utf8), for: account, synchronizable: synchronizable)
    }

    public static func data(for account: String, synchronizable: Bool = false) -> Data? {
        var q = query(account, synchronizable: synchronizable)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &result) == errSecSuccess else { return nil }
        return result as? Data
    }

    public static func string(for account: String, synchronizable: Bool = false) -> String? {
        data(for: account, synchronizable: synchronizable).flatMap { String(data: $0, encoding: .utf8) }
    }

    /// Deletes the item. Missing items are not an error.
    public static func delete(_ account: String, synchronizable: Bool = false) throws {
        let status = SecItemDelete(query(account, synchronizable: synchronizable) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw KeychainError(status: status) }
    }
}
#endif
