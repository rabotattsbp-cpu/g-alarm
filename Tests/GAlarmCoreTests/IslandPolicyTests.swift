import XCTest
import Foundation
@testable import GAlarmCore

final class IslandPolicyTests: XCTestCase {
    func testDefaultDoesNotUseLiveActivity() {
        let p = AlarmCountdownPolicy(record: AlarmRecord(enabled: true))
        XCTAssertNil(p.preAlert)
        XCTAssertNil(p.postAlert)
        XCTAssertFalse(p.needsLiveActivity)
    }
    func testIslandBeforeSignalOnly() {
        let p = AlarmCountdownPolicy(record: AlarmRecord(enabled: true, islandLeadTime: .five))
        XCTAssertEqual(p.preAlert, 300)
        XCTAssertNil(p.postAlert)
        XCTAssertTrue(p.needsLiveActivity)
    }
    func testSnoozeOnlyUnchanged() {
        let p = AlarmCountdownPolicy(record: AlarmRecord(enabled: true, snooze: .ten))
        XCTAssertNil(p.preAlert)
        XCTAssertEqual(p.postAlert, 600)
        XCTAssertTrue(p.needsLiveActivity)
    }
    func testCombinedCountdowns() {
        let p = AlarmCountdownPolicy(record: AlarmRecord(enabled: true, snooze: .fifteen, islandLeadTime: .five))
        XCTAssertEqual(p.preAlert, 300)
        XCTAssertEqual(p.postAlert, 900)
    }
    func testLegacyRecordHasNoIsland() throws {
        let json = """
        {"id":"00000000-0000-0000-0000-000000000001","hour":7,"minute":0,"label":"Будильник","days":[],"enabled":false}
        """
        let record = try JSONDecoder().decode(AlarmRecord.self, from: Data(json.utf8))
        XCTAssertNil(record.islandLeadTime)
        XCTAssertFalse(AlarmCountdownPolicy(record: record).needsLiveActivity)
    }
    func testArchiveRoundTrip() throws {
        let record = AlarmRecord(enabled: true, snooze: .five, islandLeadTime: .five)
        XCTAssertEqual(try AlarmArchive.decode(AlarmArchive.encode([record])), [record])
    }
    func testEditingIslandRequiresReplacementAndKeepsIdentity() throws {
        let old = AlarmRecord(enabled: true)
        var edited = old
        edited.islandLeadTime = .five
        let result = try AlarmMutation.prepare(input: edited, existing: true, snapshot: AlarmSnapshot(records: [old]))
        XCTAssertFalse(result.unchanged)
        XCTAssertNotEqual(result.candidate.id, old.id)
        XCTAssertEqual(result.candidate.creationKey, old.creationKey)
        XCTAssertEqual(result.candidate.islandLeadTime, .five)
    }
    func testJournalRecoveryPreservesIsland() throws {
        let old = AlarmRecord(enabled: true)
        let next = AlarmRecord(hour: 8, enabled: true, islandLeadTime: .five)
        let pending = try AlarmSnapshot(records: [old]).beginning(AlarmChange(oldID: old.id, replacement: next))
        let result = try pending.recovery(activeIDs: [next.id]).result
        XCTAssertEqual(result.records.first?.islandLeadTime, .five)
    }
}
