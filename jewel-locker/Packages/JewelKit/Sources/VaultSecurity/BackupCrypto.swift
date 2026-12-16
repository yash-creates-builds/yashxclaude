#if canImport(CryptoKit) && canImport(CommonCrypto)
import Foundation
import CryptoKit
import CommonCrypto
import Security

/// Password-protected backup file: PBKDF2-HMAC-SHA256 → 256-bit key → AES-GCM (authenticated).
///
/// File layout: "JLBK" | version (1 byte) | rounds (UInt32 BE) | salt (16 bytes) | AES-GCM combined box
/// (nonce 12 | ciphertext | tag 16).
/// - Version 2 (written now): the 25-byte header is authenticated as AES-GCM additional data, so changing the
///   rounds or salt is detected; the password is Unicode NFC-normalised (the same password typed on another
///   keyboard derives the same key); default 600,000 rounds (OWASP 2023 guidance for PBKDF2-SHA256).
/// - Version 1 (still readable): no header authentication, password used as typed.
/// Rounds read from a file are capped (`maximumRounds`) so a crafted file can't freeze the app.
/// We never store the password. Lose it → the backup can't be opened (by design).
public enum BackupCrypto {
    public enum CryptoError: Error, Equatable {
        case notABackup
        case unsupportedVersion
        case wrongPasswordOrDamaged
        case keyDerivationFailed
        case emptyPassword
        /// The header asks for an unreasonable number of rounds (damaged or crafted file).
        case invalidHeader
        /// AES-GCM could not seal the data.
        case encryptionFailed
    }

    static let magic = Data("JLBK".utf8)
    static let currentVersion: UInt8 = 2
    static let legacyVersion: UInt8 = 1
    public static let defaultRounds: UInt32 = 600_000
    /// Files asking for more than this are rejected before any key derivation.
    public static let maximumRounds: UInt32 = 5_000_000
    /// Lowest round count accepted when reading (tests use small numbers; real files use `defaultRounds`).
    static let minimumRounds: UInt32 = 1_000
    static let saltLength = 16
    static var headerLength: Int { magic.count + 1 + 4 + saltLength }

    public static func encrypt(_ plaintext: Data, password: String, rounds: UInt32 = defaultRounds) throws -> Data {
        try encrypt(plaintext, password: password, rounds: rounds, version: currentVersion)
    }

    /// `version` is internal so tests can write a legacy (v1) file.
    static func encrypt(_ plaintext: Data, password: String, rounds: UInt32, version: UInt8) throws -> Data {
        guard !password.isEmpty else { throw CryptoError.emptyPassword }
        guard (minimumRounds...maximumRounds).contains(rounds) else { throw CryptoError.invalidHeader }
        var salt = Data(count: saltLength)
        let status = salt.withUnsafeMutableBytes { SecRandomCopyBytes(kSecRandomDefault, saltLength, $0.baseAddress!) }
        guard status == errSecSuccess else { throw CryptoError.keyDerivationFailed }

        var header = Data(capacity: headerLength)
        header.append(magic)
        header.append(version)
        withUnsafeBytes(of: rounds.bigEndian) { header.append(contentsOf: $0) }
        header.append(salt)

        let key = try deriveKey(password: normalised(password, version: version), salt: salt, rounds: rounds)
        let sealed: AES.GCM.SealedBox
        do {
            sealed = version >= 2
                ? try AES.GCM.seal(plaintext, using: key, authenticating: header)
                : try AES.GCM.seal(plaintext, using: key)
        } catch {
            throw CryptoError.encryptionFailed
        }
        guard let combined = sealed.combined else { throw CryptoError.encryptionFailed }
        var output = header
        output.reserveCapacity(header.count + combined.count)
        output.append(combined)
        return output
    }

    public static func decrypt(_ data: Data, password: String) throws -> Data {
        let start = data.startIndex
        // Smallest valid box: 12-byte nonce + 16-byte tag.
        guard data.count >= headerLength + 28, data[start..<start + magic.count] == magic else {
            throw CryptoError.notABackup
        }
        let version = data[start + magic.count]
        guard version == currentVersion || version == legacyVersion else { throw CryptoError.unsupportedVersion }
        let roundsStart = start + magic.count + 1
        let rounds = data[roundsStart..<roundsStart + 4].reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
        guard (minimumRounds...maximumRounds).contains(rounds) else { throw CryptoError.invalidHeader }
        let saltStart = roundsStart + 4
        let salt = data[saltStart..<saltStart + saltLength]
        let header = data[start..<saltStart + saltLength]
        let boxData = data[(saltStart + saltLength)...]

        let box: AES.GCM.SealedBox
        do {
            box = try AES.GCM.SealedBox(combined: boxData)
        } catch {
            throw CryptoError.wrongPasswordOrDamaged
        }
        func open(_ candidate: String) throws -> Data? {
            let key = try deriveKey(password: candidate, salt: salt, rounds: rounds)
            return try? (version >= 2
                ? AES.GCM.open(box, using: key, authenticating: header)
                : AES.GCM.open(box, using: key))
        }
        guard !password.isEmpty else { throw CryptoError.wrongPasswordOrDamaged }
        if let plain = try open(normalised(password, version: version)) { return plain }
        // v1 files were written with the password exactly as typed; also try its NFC form.
        if version == legacyVersion, password.precomposedStringWithCanonicalMapping != password,
           let plain = try open(password.precomposedStringWithCanonicalMapping) {
            return plain
        }
        throw CryptoError.wrongPasswordOrDamaged
    }

    static func normalised(_ password: String, version: UInt8) -> String {
        version >= 2 ? password.precomposedStringWithCanonicalMapping : password
    }

    static func deriveKey<Salt: DataProtocol>(password: String, salt: Salt, rounds: UInt32) throws -> SymmetricKey {
        let passwordBytes = Array(password.utf8)
        let saltBytes = Array(salt)
        var derived = [UInt8](repeating: 0, count: 32)
        defer { derived.withUnsafeMutableBytes { $0.initializeMemory(as: UInt8.self, repeating: 0) } }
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
