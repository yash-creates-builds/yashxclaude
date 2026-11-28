#if canImport(CryptoKit) && canImport(CommonCrypto)
import Foundation
import CryptoKit
import CommonCrypto

/// Password-protected backup file: PBKDF2-SHA256 → 256-bit key → AES-GCM (authenticated).
///
/// File layout: "JLBK" | version (1 byte) | rounds (UInt32 BE) | salt (16 bytes) | AES-GCM combined box.
/// We never store the password. Lose it → the backup can't be opened (by design).
public enum BackupCrypto {
    public enum CryptoError: Error, Equatable {
        case notABackup
        case unsupportedVersion
        case wrongPasswordOrDamaged
        case keyDerivationFailed
        case emptyPassword
    }

    static let magic = Data("JLBK".utf8)
    static let version: UInt8 = 1
    public static let defaultRounds: UInt32 = 310_000
    static let saltLength = 16

    public static func encrypt(_ plaintext: Data, password: String, rounds: UInt32 = defaultRounds) throws -> Data {
        guard !password.isEmpty else { throw CryptoError.emptyPassword }
        var generator = SystemRandomNumberGenerator()
        let salt = Data((0..<saltLength).map { _ in UInt8.random(in: 0...255, using: &generator) })
        let key = try deriveKey(password: password, salt: salt, rounds: rounds)
        guard let combined = try AES.GCM.seal(plaintext, using: key).combined else {
            throw CryptoError.keyDerivationFailed
        }
        var output = Data()
        output.append(magic)
        output.append(version)
        withUnsafeBytes(of: rounds.bigEndian) { output.append(contentsOf: $0) }
        output.append(salt)
        output.append(combined)
        return output
    }

    public static func decrypt(_ data: Data, password: String) throws -> Data {
        let headerLength = magic.count + 1 + 4 + saltLength
        guard data.count > headerLength, data.prefix(magic.count) == magic else { throw CryptoError.notABackup }
        let bytes = [UInt8](data)
        guard bytes[magic.count] == version else { throw CryptoError.unsupportedVersion }
        let roundsStart = magic.count + 1
        let rounds = bytes[roundsStart..<roundsStart + 4].reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
        let saltStart = roundsStart + 4
        let salt = Data(bytes[saltStart..<saltStart + saltLength])
        let boxData = Data(bytes[(saltStart + saltLength)...])
        let key = try deriveKey(password: password, salt: salt, rounds: rounds)
        do {
            let box = try AES.GCM.SealedBox(combined: boxData)
            return try AES.GCM.open(box, using: key)
        } catch {
            throw CryptoError.wrongPasswordOrDamaged
        }
    }

    static func deriveKey(password: String, salt: Data, rounds: UInt32) throws -> SymmetricKey {
        let passwordBytes = Array(password.utf8)
        let saltBytes = [UInt8](salt)
        var derived = [UInt8](repeating: 0, count: 32)
        let status = passwordBytes.withUnsafeBufferPointer { passwordPointer in
            passwordPointer.withMemoryRebound(to: CChar.self) { passwordChars in
                CCKeyDerivationPBKDF(
                    CCPBKDFAlgorithm(kCCPBKDF2),
                    passwordChars.baseAddress, passwordBytes.count,
                    saltBytes, saltBytes.count,
                    CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),
                    rounds,
                    &derived, derived.count
                )
            }
        }
        guard status == Int32(kCCSuccess) else { throw CryptoError.keyDerivationFailed }
        return SymmetricKey(data: derived)
    }
}
#endif
