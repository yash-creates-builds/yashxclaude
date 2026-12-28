#if canImport(CryptoKit)
import Foundation
import CryptoKit

/// AES-256-GCM sealing with a random key. (The app's iCloud backup now uses SwiftData + CloudKit sync and no
/// longer needs this; kept as a small, tested utility.)
/// The key lives in iCloud Keychain, so only the user's own devices can open the backup.
public enum KeyedBox {
    public enum BoxError: Error, Equatable { case badKey, damaged, sealFailed }

    public static func newKey() -> Data {
        SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) }
    }

    public static func seal(_ plaintext: Data, key: Data) throws -> Data {
        guard key.count == 32 else { throw BoxError.badKey }
        do {
            guard let combined = try AES.GCM.seal(plaintext, using: SymmetricKey(data: key)).combined else {
                throw BoxError.sealFailed
            }
            return combined
        } catch let error as BoxError {
            throw error
        } catch {
            throw BoxError.sealFailed
        }
    }

    public static func open(_ sealed: Data, key: Data) throws -> Data {
        guard key.count == 32 else { throw BoxError.badKey }
        do {
            return try AES.GCM.open(AES.GCM.SealedBox(combined: sealed), using: SymmetricKey(data: key))
        } catch {
            throw BoxError.damaged
        }
    }
}
#endif
