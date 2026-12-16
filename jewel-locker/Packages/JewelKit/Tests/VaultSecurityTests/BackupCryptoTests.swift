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
