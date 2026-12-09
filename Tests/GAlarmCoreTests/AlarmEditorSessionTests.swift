import XCTest
import Foundation
@testable import GAlarmCore

final class AlarmEditorSessionTests: XCTestCase {
    func testIntentCapturedAtOpening() {
        let record = AlarmRecord(enabled: true)
        let fresh = AlarmEditorSession(newRecord: record)
        let existing = AlarmEditorSession(existing: record)
        XCTAssertFalse(fresh.isExisting)
        XCTAssertNil(fresh.original)
        XCTAssertFalse(fresh.mayDelete(draft: record))
        XCTAssertTrue(existing.isExisting)
        XCTAssertEqual(existing.original, record)
        XCTAssertTrue(existing.mayDelete(draft: record))
    }
    func testExistingLockRequiresCommittedUnlock() {
        var record = AlarmRecord()
        record.deletionLocked = true
        let session = AlarmEditorSession(existing: record)
        var draft = record; draft.deletionLocked = nil
        XCTAssertFalse(session.mayDelete(draft: draft))
        XCTAssertTrue(AlarmEditorSession(existing: draft).mayDelete(draft: draft))
        XCTAssertFalse(AlarmEditorSession(existing: draft).mayDelete(draft: record))
        XCTAssertFalse(AlarmEditorSession(existing: draft).mayDelete(draft: AlarmRecord()))
    }
    func testStaleAndDisappearingRecordsRejected() throws {
        let record = AlarmRecord(enabled: true)
        XCTAssertNoThrow(try AlarmEditorSession.verifyOriginal(record, in: [record]))
        var changed = record; changed.enabled = false
        XCTAssertThrowsError(try AlarmEditorSession.verifyOriginal(record, in: [changed]))
        changed = record; changed.deletionLocked = true
        XCTAssertThrowsError(try AlarmEditorSession.verifyOriginal(record, in: [changed]))
        XCTAssertThrowsError(try AlarmEditorSession.verifyOriginal(record, in: []))
    }
    func testEstablishedArchiveMustExist() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("alarms.json")
        XCTAssertNil(try JournalDisk.loadIfPresent(from: url))
        XCTAssertThrowsError(try JournalDisk.loadIfPresent(from: url, requiringExisting: true))
        let archive = AlarmSnapshot(records: [AlarmRecord()])
        try JournalDisk.save(archive, to: url)
        XCTAssertEqual(try JournalDisk.loadIfPresent(from: url, requiringExisting: true), archive)
        try FileManager.default.removeItem(at: url)
        XCTAssertThrowsError(try JournalDisk.loadIfPresent(from: url, requiringExisting: true))
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
    }
}
