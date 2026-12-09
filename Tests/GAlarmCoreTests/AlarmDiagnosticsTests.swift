import XCTest
import Foundation
@testable import GAlarmCore

final class AlarmDiagnosticsTests: XCTestCase {
    let alarm = AlarmRecord(enabled: true)
    func check(_ first: Set<UUID>?, _ second: Set<UUID>?, archive: Bool = true, busy: Bool = false, authorized: Bool = true, pending: AlarmChange? = nil, records: [AlarmRecord]? = nil, activities: Bool = true) -> AlarmDiagnostics {
        AlarmDiagnostics.inspect(snapshot: AlarmSnapshot(records: records ?? [alarm], pending: pending), archiveOK: archive, busy: busy, authorized: authorized, first: first, second: second, activitiesEnabled: activities)
    }
    func testHealthyAndMismatch() {
        XCTAssertTrue(check([alarm.id],[alarm.id]).consistent)
        let other = UUID()
        let mismatch = check([other],[other])
        XCTAssertEqual(mismatch.state,.mismatch)
        XCTAssertEqual(mismatch.missing,1)
        XCTAssertEqual(mismatch.unexpected,1)
    }
    func testUnknownIsNotHealthy() {
        let other = UUID()
        XCTAssertEqual(check([alarm.id,other],[alarm.id,other]).state,.mismatch)
        XCTAssertEqual(check(nil,nil).state,.systemUnavailable)
        XCTAssertEqual(check([alarm.id],[]).state,.unstable)
        XCTAssertEqual(check([],[],authorized:false).state,.permissionMissing)
        XCTAssertEqual(check([],[],archive:false).state,.archiveUnavailable)
        XCTAssertEqual(check([],[],busy:true).state,.busy)
    }
    func testPendingAndDisabledButScheduled() {
        let pending = AlarmChange(oldID:alarm.id,replacement:nil)
        XCTAssertEqual(check([alarm.id],[alarm.id],pending:pending).state,.pendingChange)
        var disabled = alarm; disabled.enabled = false
        XCTAssertEqual(check([alarm.id],[alarm.id],records:[disabled]).disabledButScheduled,1)
    }
    func testActivitiesAndEmpty() {
        var record = alarm; record.snooze = .ten
        XCTAssertFalse(check([alarm.id],[alarm.id],records:[record],activities:false).consistent)
        XCTAssertTrue(check([],[],records:[]).consistent)
    }
    func testSleepPlanAndShortNight() throws {
        let wake = Date(timeIntervalSince1970: 100000), now = wake.addingTimeInterval(-36000)
        let plan = try XCTUnwrap(GSleepPlan.make(wake:wake,sleepMinutes:480,preparationMinutes:15,now:now))
        XCTAssertEqual(wake.timeIntervalSince(plan.bedtime),495*60)
        XCTAssertEqual(wake.timeIntervalSince(plan.lightsOut),480*60)
        XCTAssertEqual(plan.minutesAvailable(after:now),480)
        XCTAssertEqual(plan.minutesAvailable(after:wake.addingTimeInterval(-3600)),45)
        XCTAssertEqual(plan.minutesAvailable(after:wake),0)
        XCTAssertNil(GSleepPlan.make(wake:wake,sleepMinutes:0,preparationMinutes:15,now:now))
        XCTAssertNil(GSleepPlan.make(wake:wake,sleepMinutes:480,preparationMinutes:15,now:wake))
    }
}
