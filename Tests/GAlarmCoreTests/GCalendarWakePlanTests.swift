import XCTest
import Foundation
@testable import GAlarmCore
final class GCalendarWakePlanTests: XCTestCase {
    private var cal: Calendar { var c = Calendar(identifier:.gregorian); c.timeZone = TimeZone(secondsFromGMT:0)!; return c }
    private func date(_ h:Int,_ m:Int = 0,day:Int = 8) -> Date { cal.date(from:DateComponents(year:2026,month:12,day:day,hour:h,minute:m))! }
    private func event(_ h:Int,day:Int = 8,allDay:Bool = false) -> BriefEvent {
        BriefEvent(title:"Встреча",start:date(h,day:day),end:date(h+1,day:day),allDay:allDay)
    }
    func testTodayAndEarlierAlarm() throws {
        let now=date(6)
        let plan=try XCTUnwrap(GCalendarWakePlan.make(events:[event(10),event(9),event(7,allDay:true)],now:now,leadMinutes:90,calendar:cal))
        XCTAssertEqual(plan.wake,date(7,30))
        XCTAssertEqual(plan.draft?.hour,7)
        XCTAssertEqual(plan.draft?.minute,30)
        XCTAssertTrue(plan.hasEarlierAlarm(records:[AlarmRecord(hour:7,enabled:true)],now:now,calendar:cal))
        XCTAssertFalse(plan.hasEarlierAlarm(records:[AlarmRecord(hour:7,enabled:false)],now:now,calendar:cal))
    }
    func testWrongDayAndPastNeverBecomeDrafts() throws {
        let later=try XCTUnwrap(GCalendarWakePlan.make(events:[event(10,day:9)],now:date(6),leadMinutes:60,calendar:cal))
        XCTAssertNil(later.draft)
        let valid=try XCTUnwrap(GCalendarWakePlan.make(events:[event(10,day:9)],now:date(20),leadMinutes:60,calendar:cal))
        XCTAssertEqual(valid.wake,date(9,day:9))
        XCTAssertNotNil(valid.draft)
        let missed=try XCTUnwrap(GCalendarWakePlan.make(events:[event(9)],now:date(8,30),leadMinutes:60,calendar:cal))
        XCTAssertNil(missed.draft)
    }
    func testIgnoreNonTimedAndOutsideHorizon() {
        XCTAssertNil(GCalendarWakePlan.make(events:[event(0,allDay:true),event(5),event(10,day:10)],now:date(6),leadMinutes:60,calendar:cal))
        XCTAssertNil(GCalendarWakePlan.make(events:[event(9)],now:date(6),leadMinutes:0,calendar:cal))
    }
    func testTravelAndPreparation() throws {
        let now=date(6)
        let lead=try XCTUnwrap(GCalendarLead(preparation:60,travel:45))
        let plan=try XCTUnwrap(GCalendarWakePlan.make(events:[event(10)],now:now,lead:lead,calendar:cal))
        XCTAssertEqual(plan.wake,date(8,15))
        XCTAssertEqual(plan.leadMinutes,105)
        XCTAssertNil(GCalendarLead(preparation:0,travel:15))
        XCTAssertNil(GCalendarLead(preparation:90,travel:181))
        XCTAssertNil(GCalendarLead(preparation:91,travel:15))
    }
    func testEarlierAlarmOnTargetDayDespiteTodaySignal() throws {
        let now=date(20)
        let plan=try XCTUnwrap(GCalendarWakePlan.make(events:[event(10,day:9)],now:now,leadMinutes:60,calendar:cal))
        let tonight=AlarmRecord(hour:21,enabled:true)
        let recurring=AlarmRecord(hour:7,days:Set(Weekday.allCases),enabled:true)
        XCTAssertTrue(plan.hasEarlierAlarm(records:[tonight,recurring],now:now,calendar:cal))
        XCTAssertFalse(plan.hasEarlierAlarm(records:[tonight],now:now,calendar:cal))
    }
    func testRefreshPolicy() {
        let now=date(6)
        XCTAssertNil(GRefreshPolicy.weatherInterval(lowPower:false,hasCity:false))
        XCTAssertEqual(GRefreshPolicy.weatherInterval(lowPower:false,hasCity:true),300)
        XCTAssertEqual(GRefreshPolicy.weatherInterval(lowPower:true,hasCity:true),900)
        XCTAssertFalse(GRefreshPolicy.shouldRefresh(now:now,previous:now.addingTimeInterval(-300),lowPower:true,manual:false))
        XCTAssertTrue(GRefreshPolicy.shouldRefresh(now:now,previous:now.addingTimeInterval(-300),lowPower:false,manual:false))
        XCTAssertTrue(GRefreshPolicy.shouldRefresh(now:now,previous:now.addingTimeInterval(-60),lowPower:true,manual:true))
        XCTAssertTrue(GRefreshPolicy.shouldRefresh(now:now,previous:now.addingTimeInterval(60),lowPower:true,manual:false))
    }
}
