import Foundation
import XCTest
@testable import GAlarmCore

final class SnoozeAndPeriodTests: XCTestCase {
    func testIntervals() { XCTAssertEqual(SnoozeInterval.allCases.map(\.seconds), [300,600,900]) }
    func testDefaultOff() { XCTAssertNil(AlarmRecord().snooze) }
    func testSnoozeRoundTrip() throws {
        for value in SnoozeInterval.allCases {
            let item = AlarmRecord(snooze: value)
            XCTAssertEqual(try AlarmArchive.decode(AlarmArchive.encode([item])), [item])
        }
    }
    func testLegacyRecord() throws {
        let item = AlarmRecord()
        let data = try JSONEncoder().encode(item)
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any]); object.removeValue(forKey: "snooze")
        XCTAssertEqual(try JSONDecoder().decode(AlarmRecord.self, from: JSONSerialization.data(withJSONObject: object)), item)
    }
    func testRejectUnsupportedSnooze() throws {
        let data = try JSONEncoder().encode(AlarmRecord())
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any]); object["snooze"] = -1
        XCTAssertThrowsError(try JSONDecoder().decode(AlarmRecord.self, from: JSONSerialization.data(withJSONObject: object)))
    }
    func testJournalPreservesSnooze() throws {
        let item = AlarmRecord(enabled: true, snooze: .ten)
        let journal = try AlarmSnapshot().beginning(.init(oldID: nil, replacement: item))
        XCTAssertEqual(try journal.recovery(activeIDs: [item.id]).result.records, [item])
    }
    func testFailedScheduleKeepsSnoozeDisabledRecord() throws {
        let item = AlarmRecord(enabled: true, snooze: .five)
        let journal = try AlarmSnapshot().beginning(.init(oldID: nil, replacement: item))
        let result = try journal.recovery(activeIDs: []).result.records.first
        XCTAssertEqual(result?.snooze, .five); XCTAssertEqual(result?.enabled, false)
    }
    func testDayPeriodBoundaries() {
        var calendar = Calendar(identifier: .gregorian); calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        for (hour, expected): (Int, DayPeriod) in [(0,.night),(4,.night),(5,.morning),(11,.morning),(12,.day),(17,.day),(18,.evening),(22,.evening),(23,.night)] {
            let date = calendar.date(from: DateComponents(year: 2026, month: 12, day: 7, hour: hour))!
            XCTAssertEqual(DayPeriod.at(date, calendar: calendar), expected)
        }
    }
    func testPeriodUsesLocalTimeZone() {
        var calendar = Calendar(identifier: .gregorian); calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let date = calendar.date(from: DateComponents(year: 2026, month: 12, day: 7, hour: 3))!
        XCTAssertEqual(DayPeriod.at(date, calendar: calendar), .night)
        calendar.timeZone = TimeZone(secondsFromGMT: 3*3600)!
        XCTAssertEqual(DayPeriod.at(date, calendar: calendar), .morning)
    }
}
