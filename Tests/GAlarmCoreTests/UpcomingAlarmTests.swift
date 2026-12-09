import Foundation
import XCTest
@testable import GAlarmCore

final class UpcomingAlarmTests: XCTestCase {
    private var utc: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(secondsFromGMT: 0)!; return c }
    private func date(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date { utc.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))! }
    func testEarliestFutureNotEarliestClockTime() {
        let late = AlarmRecord(hour: 23, enabled: true)
        let early = AlarmRecord(hour: 6, enabled: true)
        XCTAssertEqual(UpcomingAlarm.next(in: [early,late], after: date(7,8), calendar: utc)?.record.id, late.id)
    }
    func testDisabledAndInvalidAreIgnored() {
        XCTAssertNil(UpcomingAlarm.next(in: [AlarmRecord(hour: 6),AlarmRecord(hour: 25, enabled: true)], after: date(7,0), calendar: utc))
    }
    func testEmptyList() {
        XCTAssertNil(UpcomingAlarm.next(in: [], after: date(7,0), calendar: utc))
    }
    func testWeeklyNext() {
        let a = AlarmRecord(hour: 7, days: [.saturday], enabled: true)
        XCTAssertEqual(UpcomingAlarm.next(in: [a], after: date(7,8), calendar: utc)?.date, date(12,7))
    }
    func testStrictlyFuture() {
        let a = AlarmRecord(hour: 7, enabled: true)
        XCTAssertEqual(UpcomingAlarm.next(in: [a], after: date(7,7), calendar: utc)?.date, date(8,7))
    }
    func testTieStable() {
        let a = AlarmRecord(id: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!, enabled: true)
        let b = AlarmRecord(id: UUID(uuidString: "00000000-0000-0000-0000-000000000002")!, enabled: true)
        XCTAssertEqual(UpcomingAlarm.next(in: [b,a], after: date(7,0), calendar: utc)?.record.id, a.id)
    }
    func testRepeatPresets() {
        XCTAssertTrue(RepeatPreset.once.days.isEmpty)
        XCTAssertEqual(RepeatPreset.weekdays.days, [.monday,.tuesday,.wednesday,.thursday,.friday])
        XCTAssertEqual(RepeatPreset.weekend.days, [.saturday,.sunday])
        XCTAssertEqual(RepeatPreset.daily.days, Set(Weekday.allCases))
    }
}
