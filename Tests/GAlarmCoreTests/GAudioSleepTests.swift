import XCTest
import Foundation
@testable import GAlarmCore

final class GAudioSleepTests: XCTestCase {
    func testAssetReuseAndRepair() throws {
        let folder=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
        defer { try? FileManager.default.removeItem(at:folder) }
        let url=folder.appendingPathComponent("test.wav")
        let bytes=AlarmTone.breeze.wave()
        XCTAssertTrue(try GToneAsset.prepare(bytes,at:url))
        XCTAssertFalse(try GToneAsset.prepare(bytes,at:url))
        try Data(repeating:0,count:bytes.count).write(to:url)
        XCTAssertTrue(try GToneAsset.prepare(bytes,at:url))
        XCTAssertEqual(try Data(contentsOf:url),bytes)
        XCTAssertThrowsError(try GToneAsset.prepare(Data(),at:url))
    }
    func testWeeklyPlanOneShotAndDisabled() {
        var cal=Calendar(identifier:.gregorian); cal.timeZone=TimeZone(secondsFromGMT:0)!
        let now=cal.date(from:DateComponents(year:2026,month:12,day:7,hour:6))!
        let records=[AlarmRecord(hour:7,days:Set(Weekday.allCases),enabled:true),AlarmRecord(hour:8,enabled:true),AlarmRecord(hour:6,enabled:false)]
        let week=GSleepWeek.make(records:records,now:now,calendar:cal)
        XCTAssertEqual(week.days.count,7)
        XCTAssertEqual(week.daysWithAlarms,7)
        XCTAssertEqual(week.daysWithMultipleAlarms,1)
        XCTAssertEqual(week.days.first?.alarmCount,2)
        XCTAssertTrue(week.days.dropFirst().allSatisfy{$0.alarmCount == 1})
    }
    func testMidnightAndDST() {
        var cal=Calendar(identifier:.gregorian); cal.timeZone=TimeZone(identifier:"Europe/Berlin")!
        let now=cal.date(from:DateComponents(year:2026,month:3,day:28,hour:22))!
        let records=[AlarmRecord(hour:0,days:Set(Weekday.allCases),enabled:true)]
        let week=GSleepWeek.make(records:records,now:now,calendar:cal)
        XCTAssertEqual(week.days.count,7)
        XCTAssertNil(week.days[0].wake)
        XCTAssertEqual(week.days[1].wake,week.days[1].date)
        XCTAssertEqual(week.days[2].date.timeIntervalSince(week.days[1].date),23*3600)
    }
    func testSleepExtremeDatesDoNotTrap() throws {
        let now=Date(timeIntervalSince1970:0)
        let plan=try XCTUnwrap(GSleepPlan.make(wake:now.addingTimeInterval(3600),sleepMinutes:480,preparationMinutes:15,now:now))
        XCTAssertEqual(plan.minutesAvailable(after:Date(timeIntervalSince1970:-1e30)),480)
        XCTAssertEqual(plan.minutesAvailable(after:Date(timeIntervalSince1970:1e30)),0)
        XCTAssertNil(GSleepPlan.make(wake:Date(timeIntervalSince1970:.infinity),sleepMinutes:480,preparationMinutes:15,now:now))
    }
    func testHintsOnlyReflectExplicitPlan() throws {
        let now=Date(timeIntervalSince1970:1796700000)
        let week=GSleepWeek.make(records:[],now:now)
        let short=try XCTUnwrap(GSleepPlan.make(wake:now.addingTimeInterval(3600),sleepMinutes:480,preparationMinutes:15,now:now))
        XCTAssertEqual(GIntelligence.hints(plan:short,week:week,now:now),[.timeShort(minutes:435)])
        XCTAssertEqual(GIntelligence.hints(plan:nil,week:week,now:now),[.noAlarm])
        let enough=try XCTUnwrap(GSleepPlan.make(wake:now.addingTimeInterval(9*3600),sleepMinutes:480,preparationMinutes:15,now:now))
        XCTAssertEqual(GIntelligence.hints(plan:enough,week:week,now:now),[.planned])
    }
}
