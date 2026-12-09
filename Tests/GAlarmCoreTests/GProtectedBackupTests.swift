import XCTest
import Foundation
@testable import GAlarmCore

final class GProtectedBackupTests: XCTestCase {
    func testEnvelopeAndKeyValidation() throws {
        let key = Data(repeating: 7,count:32)
        XCTAssertEqual(try GProtectedBackup.keyBytes(key.base64EncodedString()),key)
        XCTAssertThrowsError(try GProtectedBackup.keyBytes("bad"))
        XCTAssertThrowsError(try GProtectedBackup.keyBytes(Data(repeating:0,count:31).base64EncodedString()))
        let value = try GProtectedBackup(sealed:Data(repeating:8,count:29))
        XCTAssertEqual(try GProtectedBackup.decode(value.encode()),value)
        XCTAssertThrowsError(try GProtectedBackup(sealed:Data(repeating:0,count:28)))
        XCTAssertThrowsError(try GProtectedBackup.decode(Data(repeating:0,count:GProtectedBackup.maxBytes+1)))
    }
    func testUnsupportedVersionAndAlgorithm() throws {
        let data = Data(repeating:1,count:40).base64EncodedString()
        for (version, algorithm) in [(2,"AES-256-GCM"),(1,"none")] {
            let bytes = try JSONSerialization.data(withJSONObject:["version":version,"algorithm":algorithm,"sealed":data])
            XCTAssertThrowsError(try GProtectedBackup.decode(bytes))
        }
    }
    func testExtendedEnvelopeCapacityAndOversize() throws {
        let value = try GProtectedBackup(sealed: Data(repeating: 255, count: GAlarmBackup.maxFileBytes + 28))
        let bytes = try value.encode()
        XCTAssertLessThanOrEqual(bytes.count, GProtectedBackup.maxFileBytes)
        XCTAssertEqual(try GProtectedBackup.decode(bytes), value)
        XCTAssertThrowsError(try GProtectedBackup(sealed: Data(repeating: 0, count: GAlarmBackup.maxFileBytes + 29)))
        XCTAssertThrowsError(try GProtectedBackup.decode(Data(repeating: 0, count: GProtectedBackup.maxFileBytes + 1)))
    }
    #if canImport(CryptoKit)
    func testExtendedEncryptedRoundTrip() throws {
        let records = [AlarmRecord(label: String(repeating: "я", count: 600_000), enabled: true)]
        let backup = try GAlarmBackup.forExport(AlarmSnapshot(records: records))
        let key = GBackupCrypto.newKey()
        let bytes = try GBackupCrypto.seal(backup, keyText: key)
        XCTAssertGreaterThan(bytes.count, GProtectedBackup.maxBytes)
        XCTAssertEqual(try GBackupCrypto.open(bytes, keyText: key), backup)
        XCTAssertThrowsError(try GBackupCrypto.open(bytes, keyText: GBackupCrypto.newKey()))
    }
    func testAuthenticatedEncryptionRoundTripAndTamper() throws {
        let backup = try GAlarmBackup(records:[AlarmRecord(label:"Private title",enabled:true)])
        let key = GBackupCrypto.newKey()
        let first = try GBackupCrypto.seal(backup,keyText:key)
        let second = try GBackupCrypto.seal(backup,keyText:key)
        XCTAssertNotEqual(first,second)
        XCTAssertFalse(String(decoding:first,as:UTF8.self).contains("Private title"))
        XCTAssertEqual(try GBackupCrypto.open(first,keyText:key),backup)
        XCTAssertThrowsError(try GBackupCrypto.open(first,keyText:GBackupCrypto.newKey()))
        var sealed = try GProtectedBackup.decode(first).sealed
        sealed[sealed.startIndex+15] ^= 1
        XCTAssertThrowsError(try GBackupCrypto.open(GProtectedBackup(sealed:sealed).encode(),keyText:key))
    }
    #endif
}
