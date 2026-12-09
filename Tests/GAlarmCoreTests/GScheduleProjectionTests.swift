import XCTest
import Foundation
@testable import GAlarmCore

final class GScheduleProjectionTests: XCTestCase {
    func testOptimizedWeekMatchesIndependentDayByDayReference() throws {
        for zone in ["Europe/Berlin","America/New_York","UTC","Australia/Lord_Howe"] {
            var cal=Calendar(identifier:.gregorian)
            cal.timeZone=try XCTUnwrap(TimeZone(identifier:zone))
            for (month,day) in [(3,28),(10,24),(12,7)] {
                let now=try XCTUnwrap(cal.date(from:DateComponents(year:2026,month:month,day:day,hour:6,minute:30)))
                let records=(0..<24).map { i in
                    AlarmRecord(hour:i,minute:i%2==0 ? 0 : 30,days:i%4==0 ? [] : i%4==1 ? [.sunday,.wednesday] : i%4==2 ? Set(Weekday.allCases) : [.monday,.friday],enabled:i%5 != 0)
                }
                let week=GScheduleProjection.week(in:records,after:now,calendar:cal)
                XCTAssertEqual(week.count,7)
                for day in week {
                    let dates=records.compactMap { GScheduleProjection.occurrence(of:$0,on:day.interval,after:now,calendar:cal) }
                    XCTAssertEqual(day.count,dates.count,zone+" "+String(describing:day.interval))
                    XCTAssertEqual(day.earliest,dates.min(),zone)
                }
            }
        }
    }
    func testStableTieAndDisabled() throws {
        let low=try XCTUnwrap(UUID(uuidString:"00000000-0000-0000-0000-000000000001"))
        let high=try XCTUnwrap(UUID(uuidString:"00000000-0000-0000-0000-000000000002"))
        var cal=Calendar(identifier:.gregorian);cal.timeZone=TimeZone(secondsFromGMT:0)!
        let now=Date(timeIntervalSince1970:1796700000)
        let first=AlarmRecord(id:low,hour:7,enabled:true)
        let second=AlarmRecord(id:high,hour:7,enabled:true)
        XCTAssertEqual(UpcomingAlarm.next(in:[second,first],after:now,calendar:cal)?.record.id,low)
        XCTAssertNil(UpcomingAlarm.next(in:[AlarmRecord(hour:7)],after:now,calendar:cal))
        XCTAssertEqual(GScheduleProjection.week(in:[first,second],after:now,calendar:cal).reduce(0){$0+$1.count},2)
    }
}
