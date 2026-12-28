#if canImport(CryptoKit) && canImport(CommonCrypto)
import XCTest
@testable import VaultSecurity

final class BackupCryptoTests: XCTestCase {
    func testRoundTrip() throws {
        let secret = Data("my jewellery".utf8)
        let sealed = try BackupCrypto.encrypt(secret, password: "correct horse", rounds: 1000)
        XCTAssertNotEqual(sealed, secret)
        XCTAssertEqual(try BackupCrypto.decrypt(sealed, password: "correct horse"), secret)
    }

    func testWrongPassword() throws {
        let sealed = try BackupCrypto.encrypt(Data("x".utf8), password: "one", rounds: 1000)
        XCTAssertThrowsError(try BackupCrypto.decrypt(sealed, password: "two")) { error in
            XCTAssertEqual(error as? BackupCrypto.CryptoError, .wrongPasswordOrDamaged)
        }
    }

    func testRejectsNonBackup() {
        XCTAssertThrowsError(try BackupCrypto.decrypt(Data(repeating: 1, count: 64), password: "x"))
    }

    func testTamperedHeaderIsDetected() throws {
        var sealed = try BackupCrypto.encrypt(Data("gold".utf8), password: "pw", rounds: 1000)
        // Flip one salt byte (header offset 4 magic + 1 version + 4 rounds).
        sealed[9] ^= 0xFF
        XCTAssertThrowsError(try BackupCrypto.decrypt(sealed, password: "pw")) { error in
            XCTAssertEqual(error as? BackupCrypto.CryptoError, .wrongPasswordOrDamaged)
        }
    }

    func testRoundsAreCappedBeforeKeyDerivation() throws {
        var sealed = try BackupCrypto.encrypt(Data("gold".utf8), password: "pw", rounds: 1000)
        // rounds = 0xFFFFFFFF would take hours of PBKDF2 — must be refused immediately.
        for i in 5..<9 { sealed[i] = 0xFF }
        XCTAssertThrowsError(try BackupCrypto.decrypt(sealed, password: "pw")) { error in
            XCTAssertEqual(error as? BackupCrypto.CryptoError, .invalidHeader)
        }
    }

    func testReadsVersion1Files() throws {
        let v1 = try BackupCrypto.encrypt(Data("old".utf8), password: "pw", rounds: 1000, version: 1)
        XCTAssertEqual(v1[4], 1)
        XCTAssertEqual(try BackupCrypto.decrypt(v1, password: "pw"), Data("old".utf8))
    }

    func testPasswordIsNormalised() throws {
        let composed = "caf\u{E9}"        // é as one scalar
        let decomposed = "cafe\u{301}"    // e + combining accent
        let sealed = try BackupCrypto.encrypt(Data("x".utf8), password: composed, rounds: 1000)
        XCTAssertEqual(try BackupCrypto.decrypt(sealed, password: decomposed), Data("x".utf8))
    }

    func testWritesVersion2WithDefaultRounds() throws {
        XCTAssertEqual(BackupCrypto.defaultRounds, 600_000)
        let sealed = try BackupCrypto.encrypt(Data("x".utf8), password: "pw", rounds: 1000)
        XCTAssertEqual(sealed[4], 2)
    }
}
#endif

#if canImport(CryptoKit)
import XCTest
@testable import VaultSecurity

final class KeyedBoxTests: XCTestCase {
    func testRoundTripAndWrongKey() throws {
        let key = KeyedBox.newKey()
        XCTAssertEqual(key.count, 32)
        let sealed = try KeyedBox.seal(Data("locker".utf8), key: key)
        XCTAssertEqual(try KeyedBox.open(sealed, key: key), Data("locker".utf8))
        XCTAssertThrowsError(try KeyedBox.open(sealed, key: KeyedBox.newKey()))
        XCTAssertThrowsError(try KeyedBox.seal(Data(), key: Data([1, 2, 3])))
    }
}
#endif
