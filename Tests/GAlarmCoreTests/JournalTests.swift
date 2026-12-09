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
    func testCancellationStillPresentMustNotCommit() throws {
        let snapshot = try pending()
        let plan = try snapshot.recovery(activeIDs: [old.id, replacement.id])
        XCTAssertThrowsError(try plan.confirmedResult(activeIDs: [old.id, replacement.id])) {
            XCTAssertEqual($0 as? JournalError, .cancellationUnconfirmed)
        }
        XCTAssertNotNil(snapshot.pending)
    }
    func testConfirmedReplacementUsesActualSystemIDs() throws {
        let plan = try pending().recovery(activeIDs: [old.id, replacement.id])
        XCTAssertEqual(try plan.confirmedResult(activeIDs: [replacement.id]).records, [replacement])
    }
    func testReplacementFiresBetweenCancellationAndCommit() throws {
        let plan = try pending().recovery(activeIDs: [old.id, replacement.id])
        let confirmed = try plan.confirmedResult(activeIDs: [])
        XCTAssertEqual(confirmed.records.first?.id, replacement.id)
        XCTAssertEqual(confirmed.records.first?.enabled, false)
        XCTAssertNil(confirmed.pending)
    }
    func testRecheckingBeforeCancellationPreservesOldIfReplacementDisappears() throws {
        let snapshot = try pending()
        XCTAssertEqual(try snapshot.recovery(activeIDs: [old.id, replacement.id]).cancel, old.id)
        let revised = try snapshot.recovery(activeIDs: [old.id])
        XCTAssertNil(revised.cancel)
        XCTAssertEqual(try revised.confirmedResult(activeIDs: [old.id]).records, [old])
    }
    func testDeletionRequiresActualCancellation() throws {
        let snapshot = try AlarmSnapshot(records: [old]).beginning(AlarmChange(oldID: old.id, replacement: nil))
        let plan = try snapshot.recovery(activeIDs: [old.id])
        XCTAssertThrowsError(try plan.confirmedResult(activeIDs: [old.id]))
        XCTAssertTrue(try plan.confirmedResult(activeIDs: []).records.isEmpty)
    }
    func testConfirmationDoesNotRemoveUnknownAlarms() throws {
        let stranger = UUID()
        let plan = try pending().recovery(activeIDs: [old.id, replacement.id, stranger])
        let confirmed = try plan.confirmedResult(activeIDs: [replacement.id, stranger])
        XCTAssertEqual(confirmed.unknownIDs(activeIDs: [replacement.id, stranger]), [stranger])
    }
    func testLateReplacementCannotBecomeOrphan() throws {
        let snapshot = try pending()
        let first = try snapshot.recovery(activeIDs: [old.id])
        XCTAssertNil(first.cancel)
        XCTAssertThrowsError(try first.confirmedResult(activeIDs: [old.id, replacement.id])) {
            XCTAssertEqual($0 as? JournalError, .systemStateChanged)
        }
        let retry = try snapshot.recovery(activeIDs: [old.id, replacement.id])
        XCTAssertEqual(retry.cancel, old.id)
        XCTAssertEqual(try retry.confirmedResult(activeIDs: [replacement.id]).records, [replacement])
    }
    func testLateOldSignalDuringDeleteMustBeCancelled() throws {
        let snapshot = try AlarmSnapshot(records: [old]).beginning(AlarmChange(oldID: old.id, replacement: nil))
        let first = try snapshot.recovery(activeIDs: [])
        XCTAssertNil(first.cancel)
        XCTAssertThrowsError(try first.confirmedResult(activeIDs: [old.id]))
        XCTAssertEqual(try snapshot.recovery(activeIDs: [old.id]).cancel, old.id)
    }
    func testLateCreationRetainsPendingUntilVerified() throws {
        let snapshot = try AlarmSnapshot().beginning(AlarmChange(oldID: nil, replacement: replacement))
        let first = try snapshot.recovery(activeIDs: [])
        XCTAssertThrowsError(try first.confirmedResult(activeIDs: [replacement.id]))
        let retry = try snapshot.recovery(activeIDs: [replacement.id])
        XCTAssertEqual(try retry.confirmedResult(activeIDs: [replacement.id]).records, [replacement])
    }
    func testUnrelatedSignalChangeDoesNotBlockRecovery() throws {
        let stranger = UUID()
        let plan = try pending().recovery(activeIDs: [old.id])
        let confirmed = try plan.confirmedResult(activeIDs: [old.id, stranger])
        XCTAssertEqual(confirmed.records, [old])
        XCTAssertEqual(confirmed.unknownIDs(activeIDs: [old.id, stranger]), [stranger])
    }
    func testOrdinaryRefreshUsesLatestIDs() throws {
        let plan = try AlarmSnapshot(records: [old]).recovery(activeIDs: [old.id])
        XCTAssertEqual(try plan.confirmedResult(activeIDs: []).records.first?.enabled, false)
    }
    func testUnstableObservationPreservesDiskJournalForRetry() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("alarms.json")
        let snapshot = try pending()
        try JournalDisk.save(snapshot, to: url)
        let plan = try JournalDisk.load(from: url).recovery(activeIDs: [old.id])
        XCTAssertThrowsError(try JournalDisk.save(plan.confirmedResult(activeIDs: [old.id, replacement.id]), to: url))
        XCTAssertEqual(try JournalDisk.load(from: url), snapshot)
    }
    func testAlreadyFiredOneShotDisabled() throws {
        let result = try AlarmSnapshot(records: [old]).recovery(activeIDs: []).result
        XCTAssertFalse(result.records[0].enabled)
    }
}
