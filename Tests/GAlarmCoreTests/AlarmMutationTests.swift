import XCTest
import Foundation
@testable import GAlarmCore

final class AlarmMutationTests: XCTestCase {
    private let input = AlarmRecord(hour: 7, enabled: true)
    private func created() throws -> AlarmMutation {
        try AlarmMutation.prepare(input: input, existing: false, snapshot: AlarmSnapshot())
    }
    private func disabledFallback() throws -> AlarmRecord {
        var record = try created().candidate
        record.enabled = false
        return record
    }

    func testNewCreationHasStableKey() throws {
        let mutation = try created()
        XCTAssertNil(mutation.old)
        XCTAssertEqual(mutation.candidate.id, input.id)
        XCTAssertEqual(mutation.candidate.creationKey, input.id)
        XCTAssertFalse(mutation.unchanged)
    }
    func testRepeatedSuccessfulCreationIsNoOp() throws {
        let first = try created()
        let retry = try AlarmMutation.prepare(input: input, existing: false, snapshot: AlarmSnapshot(records: [first.candidate]))
        XCTAssertTrue(retry.unchanged)
        XCTAssertEqual(retry.candidate, first.candidate)
    }
    func testRetryAfterFailedCreationPreservesLogicalKeyAcrossReplacement() throws {
        let fallback = try disabledFallback()
        let newSystemID = UUID()
        let retry = try AlarmMutation.prepare(input: input, existing: false, snapshot: AlarmSnapshot(records: [fallback]), newID: { newSystemID })
        XCTAssertEqual(retry.old, fallback)
        XCTAssertEqual(retry.candidate.id, newSystemID)
        XCTAssertEqual(retry.candidate.creationKey, input.id)
        let again = try AlarmMutation.prepare(input: input, existing: false, snapshot: AlarmSnapshot(records: [retry.candidate]))
        XCTAssertTrue(again.unchanged)
        XCTAssertEqual(again.candidate.id, newSystemID)
    }
    func testRepeatedEditAfterSystemIDChangesIsNoOp() throws {
        var edited = input
        edited.hour = 8
        let first = try AlarmMutation.prepare(input: edited, existing: true, snapshot: AlarmSnapshot(records: [input]))
        let retry = try AlarmMutation.prepare(input: edited, existing: true, snapshot: AlarmSnapshot(records: [first.candidate]))
        XCTAssertTrue(retry.unchanged)
        XCTAssertEqual(first.candidate.creationKey, input.id)
    }
    func testStaleEditorCannotOverwriteChangedRecord() throws {
        var edited = input
        edited.hour = 8
        let first = try AlarmMutation.prepare(input: edited, existing: true, snapshot: AlarmSnapshot(records: [input]))
        var stale = input
        stale.hour = 9
        XCTAssertThrowsError(try AlarmMutation.prepare(input: stale, existing: true, snapshot: AlarmSnapshot(records: [first.candidate])))
    }
    func testLegacyUnchangedEditDoesNotAllocateSystemID() throws {
        let result = try AlarmMutation.prepare(input: input, existing: true, snapshot: AlarmSnapshot(records: [input]))
        XCTAssertTrue(result.unchanged)
        XCTAssertNil(result.candidate.creationID)
        XCTAssertEqual(result.candidate.id, input.id)
    }
    func testConfirmationRequiresExactRecordAndNoPending() throws {
        let mutation = try created()
        XCTAssertTrue(mutation.confirmed(in: AlarmSnapshot(records: [mutation.candidate])))
        var wrong = mutation.candidate
        wrong.hour = 8
        XCTAssertFalse(mutation.confirmed(in: AlarmSnapshot(records: [wrong])))
        wrong = mutation.candidate
        wrong.enabled = false
        XCTAssertFalse(mutation.confirmed(in: AlarmSnapshot(records: [wrong])))
        let pending = try AlarmSnapshot().beginning(AlarmChange(oldID: nil, replacement: mutation.candidate))
        XCTAssertFalse(mutation.confirmed(in: pending))
        XCTAssertThrowsError(try AlarmMutation.prepare(input: input, existing: false, snapshot: pending))
    }
    func testDuplicateLogicalIDsRejected() throws {
        let first = try created().candidate
        var second = first
        second.id = UUID()
        XCTAssertThrowsError(try AlarmSnapshot(records: [first,second]).validate())
    }
    func testPendingReplacementCannotStealAnotherLogicalID() throws {
        let first = try created().candidate
        let second = AlarmRecord(hour: 10, enabled: true)
        var wrong = second
        wrong.id = UUID()
        wrong.creationID = first.creationKey
        XCTAssertThrowsError(try AlarmSnapshot(records: [first,second]).beginning(AlarmChange(oldID: second.id, replacement: wrong)))
    }
    func testPendingReplacementMustKeepOldLogicalID() throws {
        let old = try created().candidate
        var wrong = old
        wrong.id = UUID()
        wrong.creationID = UUID()
        XCTAssertThrowsError(try AlarmSnapshot(records: [old]).beginning(AlarmChange(oldID: old.id, replacement: wrong)))
    }
    func testLegacyArchiveStillDecodes() throws {
        let json = """
        {"id":"00000000-0000-0000-0000-000000000001","hour":7,"minute":0,"label":"Будильник","days":[],"enabled":false}
        """
        let old = try JSONDecoder().decode(AlarmRecord.self, from: Data(json.utf8))
        XCTAssertNil(old.creationID)
        XCTAssertEqual(old.creationKey, old.id)
    }
    func testLogicalIdentitySurvivesDiskRecovery() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("alarms.json")
        let fallback = try disabledFallback()
        let mutation = try AlarmMutation.prepare(input: input, existing: false, snapshot: AlarmSnapshot(records: [fallback]))
        let pending = try AlarmSnapshot(records: [fallback]).beginning(AlarmChange(oldID: fallback.id, replacement: mutation.candidate))
        try JournalDisk.save(pending, to: url)
        let recovered = try JournalDisk.load(from: url).recovery(activeIDs: [mutation.candidate.id]).result
        try JournalDisk.save(recovered, to: url)
        let retry = try AlarmMutation.prepare(input: input, existing: false, snapshot: JournalDisk.load(from: url))
        XCTAssertTrue(retry.unchanged)
        XCTAssertEqual(retry.candidate.creationKey, input.id)
    }
    func testDistinctNewRequestsRemainIndependent() throws {
        let first = try created().candidate
        var other = input
        other.id = UUID()
        let mutation = try AlarmMutation.prepare(input: other, existing: false, snapshot: AlarmSnapshot(records: [first]))
        XCTAssertNil(mutation.old)
        XCTAssertNotEqual(mutation.candidate.creationKey, first.creationKey)
    }
}
