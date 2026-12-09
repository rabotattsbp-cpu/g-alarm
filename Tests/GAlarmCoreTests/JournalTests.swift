import XCTest
import Foundation
@testable import GAlarmCore

final class JournalTests: XCTestCase {
    private let old = AlarmRecord(hour: 7, enabled: true)
    private let replacement = AlarmRecord(hour: 8, enabled: true)
    private func pending() throws -> AlarmSnapshot {
        try AlarmSnapshot(records: [old]).beginning(AlarmChange(oldID: old.id, replacement: replacement))
    }
    func testCrashBeforeSchedule() throws {
        let plan = try pending().recovery(activeIDs: [old.id])
        XCTAssertNil(plan.cancel); XCTAssertEqual(plan.result.records, [old]); XCTAssertNil(plan.result.pending)
    }
    func testCrashAfterScheduleBeforeCancel() throws {
        let plan = try pending().recovery(activeIDs: [old.id, replacement.id])
        XCTAssertEqual(plan.cancel, old.id); XCTAssertEqual(plan.result.records, [replacement]); XCTAssertNil(plan.result.pending)
    }
    func testCrashAfterCancelBeforeCommit() throws {
        let plan = try pending().recovery(activeIDs: [replacement.id])
        XCTAssertNil(plan.cancel); XCTAssertEqual(plan.result.records, [replacement])
    }
    func testMissingBothNeverReschedules() throws {
        let plan = try pending().recovery(activeIDs: [])
        XCTAssertNil(plan.cancel); XCTAssertEqual(plan.result.records.first?.id, old.id); XCTAssertEqual(plan.result.records.first?.enabled, false)
    }
    func testCreationInterrupted() throws {
        let plan = try AlarmSnapshot().beginning(AlarmChange(oldID: nil, replacement: replacement)).recovery(activeIDs: [])
        XCTAssertEqual(plan.result.records.first?.id, replacement.id); XCTAssertEqual(plan.result.records.first?.enabled, false)
    }
    func testCreationConfirmed() throws {
        let plan = try AlarmSnapshot().beginning(AlarmChange(oldID: nil, replacement: replacement)).recovery(activeIDs: [replacement.id])
        XCTAssertEqual(plan.result.records, [replacement]); XCTAssertNil(plan.cancel)
    }
    func testDisableRecovery() throws {
        var disabled = replacement; disabled.enabled = false
        let plan = try AlarmSnapshot(records: [old]).beginning(AlarmChange(oldID: old.id, replacement: disabled)).recovery(activeIDs: [old.id])
        XCTAssertEqual(plan.cancel, old.id); XCTAssertEqual(plan.result.records, [disabled])
    }
    func testDeleteRecovery() throws {
        let plan = try AlarmSnapshot(records: [old]).beginning(AlarmChange(oldID: old.id, replacement: nil)).recovery(activeIDs: [old.id])
        XCTAssertEqual(plan.cancel, old.id); XCTAssertTrue(plan.result.records.isEmpty)
    }
    func testUnknownNeverCancelled() throws {
        let stranger = UUID(); let snapshot = try pending()
        XCTAssertEqual(snapshot.unknownIDs(activeIDs: [old.id, replacement.id, stranger]), [stranger])
        XCTAssertEqual(try snapshot.recovery(activeIDs: [old.id, replacement.id, stranger]).cancel, old.id)
    }
    func testDuplicateArchiveRejected() { XCTAssertThrowsError(try AlarmSnapshot(records: [old,old]).validate()) }
    func testMissingOldRejected() { XCTAssertThrowsError(try AlarmSnapshot().beginning(AlarmChange(oldID: old.id, replacement: replacement))) }
    func testSecondPendingRejected() throws { XCTAssertThrowsError(try pending().beginning(AlarmChange(oldID: old.id, replacement: nil))) }
    func testDiskRoundTripAndInvalidWritePreservesFile() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("alarms.json"); let snapshot = try pending()
        try JournalDisk.save(snapshot, to: url); XCTAssertEqual(try JournalDisk.load(from: url), snapshot)
        XCTAssertThrowsError(try JournalDisk.save(AlarmSnapshot(records: [old,old]), to: url))
        XCTAssertEqual(try JournalDisk.load(from: url), snapshot)
    }
    func testCorruptDiskNotOverwritten() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        let data = Data("invalid".utf8); try data.write(to: url)
        XCTAssertThrowsError(try JournalDisk.load(from: url)); XCTAssertEqual(try Data(contentsOf: url), data)
    }
    func testAlreadyFiredOneShotDisabled() throws {
        let result = try AlarmSnapshot(records: [old]).recovery(activeIDs: []).result
        XCTAssertFalse(result.records[0].enabled)
    }
}
