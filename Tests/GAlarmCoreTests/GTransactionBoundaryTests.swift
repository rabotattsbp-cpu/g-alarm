import XCTest
import Foundation
@testable import GAlarmCore

final class GTransactionBoundaryTests: XCTestCase {
    func testPendingReplacementCanBeStoppedWithoutExposingUnknownIDs() throws {
        let old = AlarmRecord(hour:7,enabled:true)
        var replacement = AlarmRecord(hour:8,enabled:true)
        replacement.creationID = old.creationKey
        let pending = try AlarmSnapshot(records:[old]).beginning(AlarmChange(oldID:old.id,replacement:replacement))
        XCTAssertEqual(pending.ringingRecord(alertingIDs:[replacement.id]),replacement)
        XCTAssertEqual(pending.ringingRecord(alertingIDs:[old.id]),old)
        XCTAssertNil(pending.ringingRecord(alertingIDs:[UUID()]))
        XCTAssertNil(AlarmSnapshot(records:[old]).ringingRecord(alertingIDs:[replacement.id]))
    }
    func testCalendarConfirmationRejectsChangedOrExpiredEvent() throws {
        var calendar=Calendar(identifier:.gregorian);calendar.timeZone=TimeZone(secondsFromGMT:0)!
        let now=try XCTUnwrap(calendar.date(from:DateComponents(year:2026,month:12,day:8,hour:6)))
        let start=now.addingTimeInterval(4*3600)
        let event=BriefEvent(title:"Meeting",start:start,end:start.addingTimeInterval(3600))
        let lead=try XCTUnwrap(GCalendarLead(preparation:60,travel:30))
        let original=try XCTUnwrap(GCalendarWakePlan.make(events:[event],now:now,lead:lead,calendar:calendar))
        XCTAssertTrue(original.matchesConfirmation(GCalendarWakePlan.make(events:[event],now:now.addingTimeInterval(5),lead:lead,calendar:calendar)))
        XCTAssertFalse(original.matchesConfirmation(nil))
        let changed=BriefEvent(title:"Meeting",start:start.addingTimeInterval(60),end:start.addingTimeInterval(3600))
        XCTAssertFalse(original.matchesConfirmation(GCalendarWakePlan.make(events:[changed],now:now,lead:lead,calendar:calendar)))
        XCTAssertFalse(original.matchesConfirmation(GCalendarWakePlan.make(events:[event],now:original.wake,lead:lead,calendar:calendar)))
    }
}
