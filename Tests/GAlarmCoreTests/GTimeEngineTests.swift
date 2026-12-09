import XCTest
import Foundation
@testable import GAlarmCore

final class GTimeEngineTests: XCTestCase {
    private func calendar(_ zone: String, identifier: Calendar.Identifier = .gregorian) throws -> Calendar {
        var c = Calendar(identifier: identifier)
        c.timeZone = try XCTUnwrap(TimeZone(identifier: zone))
        return c
    }
    private func instant(_ iso: String) throws -> Date {
        try XCTUnwrap(ISO8601DateFormatter().date(from: iso))
    }
    private func legacy(_ record: AlarmRecord, now: Date, calendar: Calendar) -> Date? {
        // Independent original matching rule. Preserve its DST gap/overlap semantics.
        let days: [Weekday?] = record.days.isEmpty ? [nil] : record.days.map(Optional.some)
        return days.compactMap { day in
            calendar.nextDate(after: now, matching: DateComponents(hour: record.hour, minute: record.minute,
                second: 0, weekday: day?.rawValue), matchingPolicy: .nextTime, repeatedTimePolicy: .first, direction: .forward)
        }.min()
    }
    func testCivilDayLengthsAndDateLineSkip() throws {
        let cases: [(String,String,Double)] = [
            ("Europe/Berlin","2026-03-29T00:00:00Z",23),
            ("Europe/Berlin","2026-10-25T00:00:00Z",25),
            ("America/New_York","2026-03-08T06:00:00Z",23),
            ("America/New_York","2026-11-01T04:00:00Z",25),
            ("Australia/Lord_Howe","2026-10-03T14:00:00Z",23.5),
            ("Australia/Lord_Howe","2026-04-04T14:00:00Z",24.5),
            ("Asia/Kathmandu","2026-12-09T00:00:00Z",24),
            ("Pacific/Apia","2011-12-29T12:00:00Z",24)
        ]
        for (zone, iso, hours) in cases {
            let c = try calendar(zone), now = try instant(iso)
            let days = GTimeEngine.dayIntervals(from: now, count: 7, calendar: c)
            XCTAssertEqual(days.count, 7, zone)
            XCTAssertEqual(try XCTUnwrap(days.first).duration, hours * 3600, zone)
            for (a,b) in zip(days, days.dropFirst()) { XCTAssertEqual(a.end, b.start, zone) }
            XCTAssertEqual(Set(days.map(\.start)).count, 7)
            if zone == "Pacific/Apia" { XCTAssertEqual(c.component(.day, from: days[1].start), 31) }
        }
    }
    func testLeapAndCenturyBoundaries() throws {
        let c = try calendar("UTC")
        for (iso, expected) in [("2024-02-28T23:59:59Z","2024-02-29T00:00:00Z"),
                                ("2100-02-28T23:59:59Z","2100-03-01T00:00:00Z"),
                                ("2000-02-28T23:59:59Z","2000-02-29T00:00:00Z"),
                                ("2026-12-31T23:59:59Z","2027-01-01T00:00:00Z")] {
            let now = try instant(iso)
            XCTAssertEqual(AlarmRecord(hour: 0).nextOccurrence(after: now, calendar: c), try instant(expected))
        }
    }
    func testFixedExpectedDSTAndTimezone() throws {
        let berlin = try calendar("Europe/Berlin"), utc = try calendar("UTC")
        let alarm = AlarmRecord(hour: 2, minute: 30, days: [.sunday], enabled: true)
        XCTAssertEqual(alarm.nextOccurrence(after: try instant("2026-03-29T00:00:00Z"), calendar: berlin), try instant("2026-03-29T01:00:00Z"))
        XCTAssertEqual(alarm.nextOccurrence(after: try instant("2026-10-25T00:00:00Z"), calendar: berlin), try instant("2026-10-25T00:30:00Z"))
        let now = try instant("2026-12-09T00:00:00Z"), daily = AlarmRecord(hour: 7, enabled: true)
        XCTAssertEqual(daily.nextOccurrence(after: now, calendar: utc), try instant("2026-12-09T07:00:00Z"))
        XCTAssertEqual(daily.nextOccurrence(after: now, calendar: berlin), try instant("2026-12-09T06:00:00Z"))
        XCTAssertEqual(daily.nextOccurrence(after: now, calendar: try calendar("Asia/Kathmandu")), try instant("2026-12-09T01:15:00Z"))
    }
    func testAllWeekdayMasksAgainstOriginalPolicy() throws {
        let cases = [("UTC","2026-12-09T06:30:00Z"),("Europe/Berlin","2026-03-29T00:00:00Z"),
                     ("Europe/Berlin","2026-10-25T00:45:00Z"),("America/New_York","2026-11-01T04:00:00Z"),
                     ("Australia/Lord_Howe","2026-10-03T14:00:00Z"),("Pacific/Apia","2011-12-29T12:00:00Z")]
        var count = 0
        for (zone, iso) in cases {
            let c = try calendar(zone), now = try instant(iso)
            for mask in 0..<128 {
                let days = Set(Weekday.ordered.enumerated().compactMap { i, day in mask & (1 << i) != 0 ? day : nil })
                for (hour, minute) in [(0,0),(2,15),(2,30),(7,0),(23,59)] {
                    let r = AlarmRecord(hour: hour, minute: minute, days: days, enabled: true)
                    let actual = r.nextOccurrence(after: now, calendar: c)
                    XCTAssertEqual(actual, legacy(r, now: now, calendar: c), "\(zone) mask=\(mask)")
                    if let actual { XCTAssertGreaterThan(actual, now) }
                    count += 1
                }
            }
        }
        XCTAssertEqual(count, 3840)
        print("G TIME legacy compatibility cases: \(count)")
    }
    func testNonGregorianCalendarAndMinuteFloor() throws {
        for id: Calendar.Identifier in [.buddhist, .hebrew, .islamicCivil] {
            let c = try calendar("Asia/Kathmandu", identifier: id)
            let now = try instant("2026-12-09T06:00:00Z").addingTimeInterval(12.75)
            let floor = try XCTUnwrap(GTimeEngine.minuteFloor(now, calendar: c))
            XCTAssertEqual(c.component(.second, from: floor), 0)
            XCTAssertEqual(now.timeIntervalSince(floor), 12.75, accuracy: 0.001)
            let days = GTimeEngine.dayIntervals(from: now, count: 7, calendar: c)
            XCTAssertEqual(days.count, 7)
            let alarm = AlarmRecord(hour: 8, days: [.wednesday,.friday], enabled: true)
            XCTAssertEqual(alarm.nextOccurrence(after: now, calendar: c), legacy(alarm, now: now, calendar: c))
        }
    }
    func testCalendarLeadUsesElapsedTimeAcrossDST() throws {
        let c = try calendar("Europe/Berlin")
        let now = try instant("2026-03-28T22:00:00Z")
        let start = try instant("2026-03-29T02:00:00Z").addingTimeInterval(35.5)
        let event = BriefEvent(title: "Synthetic fixture", start: start, end: start.addingTimeInterval(3600))
        let plan = try XCTUnwrap(GCalendarWakePlan.make(events: [event], now: now, leadMinutes: 120, calendar: c))
        XCTAssertEqual(plan.wake, try instant("2026-03-29T00:00:00Z"))
        XCTAssertEqual(plan.draft?.hour, 1)
        XCTAssertEqual(plan.draft?.minute, 0)
    }
}
