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
    func testExtendedExportPreservesLargeAndLongLabelArchives() throws {
        let records = (0..<251).map { _ in AlarmRecord(label: "Утро", enabled: true) } +
            [AlarmRecord(label: String(repeating: "я", count: 257), enabled: true)]
        let snapshot = AlarmSnapshot(records: records)
        try snapshot.validate()
        XCTAssertThrowsError(try GAlarmBackup(records: records))
        let copy = try GAlarmBackup.forExport(snapshot)
        XCTAssertEqual(copy.version, 2)
        XCTAssertEqual(copy.kind, "GAlarmFullBackup")
        XCTAssertEqual(try GAlarmBackup.decode(copy.encode()).records, records)
        let restored = try copy.additions(to: AlarmSnapshot())
        XCTAssertEqual(restored.count, records.count)
        XCTAssertTrue(restored.allSatisfy { !$0.enabled })
        XCTAssertEqual(restored.map(\.label), records.map(\.label))
        XCTAssertEqual(restored.map(\.creationKey), records.map(\.creationKey))
        XCTAssertEqual(try copy.additions(to: AlarmSnapshot(records: restored)), [])
    }

    func testOrdinaryExportRetainsLegacyFormatAndExtendedMarkerIsRequired() throws {
        let copy = try GAlarmBackup.forExport(AlarmSnapshot(records: [AlarmRecord()]))
        XCTAssertEqual(copy.version, 1)
        XCTAssertNil(copy.kind)
        XCTAssertEqual(try GAlarmBackup.decode(copy.encode()), copy)
        for raw in [#"{"version":2,"records":[]}"#, #"{"version":2,"kind":"wrong","records":[]}"#, #"{"version":1,"kind":"GAlarmFullBackup","records":[]}"#] {
            XCTAssertThrowsError(try GAlarmBackup.decode(Data(raw.utf8)))
        }
    }

    func testLargeExportAndRestoreOverflowFailBeforeMutation() throws {
        let large = AlarmRecord(label: String(repeating: "x", count: JournalDisk.maxBytes - 1024))
        let snapshot = AlarmSnapshot(records: [large])
        let copy = try GAlarmBackup.forExport(snapshot)
        XCTAssertGreaterThan(try copy.encode().count, GAlarmBackup.maxBytes)
        XCTAssertEqual(try GAlarmBackup.decode(copy.encode()).records, [large])
        let existing = AlarmSnapshot(records: [AlarmRecord(label: String(repeating: "y", count: 2048))])
        XCTAssertThrowsError(try copy.additions(to: existing)) { error in
            guard case GAlarmBackup.Failure.tooLarge = error else { return XCTFail("wrong error: \(error)") }
        }
        XCTAssertEqual(existing.records.count, 1)
        XCTAssertThrowsError(try GAlarmBackup.forExport(AlarmSnapshot(records: [AlarmRecord(label: String(repeating: "z", count: JournalDisk.maxBytes))])))
    }

    func testPendingSnapshotCannotBeExported() throws {
        let record = AlarmRecord()
        let snapshot = try AlarmSnapshot(records: [record]).beginning(AlarmChange(oldID: record.id, replacement: nil))
        XCTAssertThrowsError(try GAlarmBackup.forExport(snapshot))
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
