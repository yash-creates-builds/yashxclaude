#if canImport(Security) && !os(Linux)
import Foundation
import Security

/// Tiny Keychain wrapper. `synchronizable` items travel with the user's iCloud Keychain to their other devices.
public enum Keychain {
    public static let service = "com.jewelchief.app"

    private static func query(_ account: String, synchronizable: Bool) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecAttrSynchronizable as String: synchronizable ? kCFBooleanTrue as Any : kCFBooleanFalse as Any,
        ]
    }

    @discardableResult
    public static func set(_ data: Data, for account: String, synchronizable: Bool = false) -> Bool {
        let base = query(account, synchronizable: synchronizable)
        SecItemDelete(base as CFDictionary)
        var add = base
        add[kSecValueData as String] = data
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        return SecItemAdd(add as CFDictionary, nil) == errSecSuccess
    }

    public static func data(for account: String, synchronizable: Bool = false) -> Data? {
        var q = query(account, synchronizable: synchronizable)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &result) == errSecSuccess else { return nil }
        return result as? Data
    }

    public static func delete(_ account: String, synchronizable: Bool = false) {
        SecItemDelete(query(account, synchronizable: synchronizable) as CFDictionary)
    }

    public static func string(for account: String) -> String? {
        data(for: account).flatMap { String(data: $0, encoding: .utf8) }
    }

    public static func set(_ string: String, for account: String) {
        set(Data(string.utf8), for: account)
    }
}
#endif
