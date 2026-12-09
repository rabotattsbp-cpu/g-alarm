import XCTest
import Foundation
@testable import GAlarmCore

final class GAlarmBackupTests: XCTestCase {
    func testRoundTripAndRestoreDisabled() throws {
        var record = AlarmRecord(hour:7,minute:30,label:"Утро",days:[.monday],enabled:true,snooze:.ten,tone:.gentle)
        record.deletionLocked = true
        let backup = try GAlarmBackup.decode(GAlarmBackup(records:[record]).encode())
        XCTAssertEqual(backup.records,[record])
        let imported = try backup.additions(to: AlarmSnapshot())
        XCTAssertEqual(imported.count,1)
        XCTAssertFalse(imported[0].enabled)
        XCTAssertTrue(imported[0].isProtectedFromDeletion)
        XCTAssertEqual(imported[0].tone,.gentle)
        XCTAssertEqual(imported[0].creationKey,record.creationKey)
        XCTAssertNotEqual(imported[0].id,record.id)
        XCTAssertEqual(try backup.additions(to:AlarmSnapshot(records:imported)),[])
    }
    func testExistingRecordsNeverOverwritten() throws {
        let record = AlarmRecord(enabled:true)
        var changed = record; changed.hour = 9
        let backup = try GAlarmBackup(records:[record])
        XCTAssertEqual(try backup.additions(to:AlarmSnapshot(records:[changed])),[])
        XCTAssertThrowsError(try backup.additions(to:AlarmSnapshot(records:[changed],pending:AlarmChange(oldID:changed.id,replacement:nil))))
        XCTAssertThrowsError(try backup.additions(to:AlarmSnapshot(),newID:{record.id}))
    }
    func testMalformedAndOversizedBackupRejected() throws {
        XCTAssertThrowsError(try GAlarmBackup.decode(Data("bad".utf8)))
        XCTAssertThrowsError(try GAlarmBackup.decode(Data(repeating:0,count:GAlarmBackup.maxBytes+1)))
        XCTAssertThrowsError(try GAlarmBackup.decode(Data(#"{"version":2,"records":[]}"#.utf8)))
        let record = AlarmRecord()
        XCTAssertThrowsError(try GAlarmBackup(records:[record,record]))
        XCTAssertThrowsError(try GAlarmBackup(records:(0...250).map{_ in AlarmRecord()}))
    }
    func testExplicitDefaults() {
        let draft = AlarmRecord(hour:8,enabled:true)
        let defaults = GAlarmDefaults(toneKey:"gentle",snoozeMinutes:10)
        let next = defaults.applying(to:draft)
        XCTAssertEqual(next.tone,.gentle)
        XCTAssertEqual(next.snooze,.ten)
        XCTAssertEqual(next.id,draft.id)
        XCTAssertEqual(next.hour,8)
        XCTAssertEqual(GAlarmDefaults(toneKey:"invalid",snoozeMinutes:99),GAlarmDefaults())
        XCTAssertNil(draft.tone)
    }
}
