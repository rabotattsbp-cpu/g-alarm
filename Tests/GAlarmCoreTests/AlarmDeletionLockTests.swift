import Foundation
import XCTest
@testable import GAlarmCore
final class AlarmDeletionLockTests: XCTestCase {
    func testLegacyRecordUnlocked() throws {
        let data = Data(#"{"id":"00000000-0000-0000-0000-000000000001","hour":7,"minute":0,"label":"Утро","days":[],"enabled":false}"#.utf8)
        XCTAssertFalse(try JSONDecoder().decode(AlarmRecord.self, from: data).isProtectedFromDeletion)
    }
    func testLockSurvivesArchive() throws {
        var record = AlarmRecord(); record.deletionLocked = true
        XCTAssertTrue(try AlarmArchive.decode(AlarmArchive.encode([record]))[0].isProtectedFromDeletion)
    }
    func testUnlockedFalse() {
        var record = AlarmRecord(); record.deletionLocked = false
        XCTAssertFalse(record.isProtectedFromDeletion)
    }
}
