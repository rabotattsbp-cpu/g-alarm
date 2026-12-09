import Foundation
import XCTest
@testable import GAlarmCore
final class AuditRegressionTests: XCTestCase {
    func testProtectedDeletionRejectedAtJournalBoundary() throws {
        var record = AlarmRecord(enabled: true); record.deletionLocked = true
        let archive = AlarmSnapshot(records: [record])
        XCTAssertThrowsError(try archive.beginning(AlarmChange(oldID: record.id, replacement: nil)))
        var updated = record; updated.deletionLocked = nil
        let edit = try AlarmMutation.prepare(input: updated, existing: true, snapshot: archive)
        XCTAssertNoThrow(try archive.beginning(AlarmChange(oldID: record.id, replacement: edit.candidate)))
        XCTAssertNoThrow(try AlarmSnapshot(records: [updated]).beginning(AlarmChange(oldID: updated.id, replacement: nil)))
    }
    func testForecastExpiresAtCityMidnightEvenWhenCurrentIsFresh() throws {
        let now = Date(timeIntervalSince1970: 1_800_057_000)
        let zone = TimeZone(secondsFromGMT: 0)!
        var cal = Calendar(identifier: .gregorian); cal.timeZone = zone
        let midnight = cal.startOfDay(for: now).addingTimeInterval(86400)
        let before = midnight.addingTimeInterval(-60)
        let forecast = DayForecast(minimum: 1, maximum: 10, precipitationChance: 30, sunrise: nil, sunset: nil, timezone: zone, day: before)
        XCTAssertTrue(forecast.applies(at: before))
        XCTAssertFalse(forecast.applies(at: midnight))
        let report = WeatherReport(place: .init(name: "Тест", latitude: 0, longitude: 0), current: .init(temperature: 3, code: 0, observed: before), forecast: forecast)
        XCTAssertTrue(report.isFresh(at: midnight))
        XCTAssertNil(report.forecast(at: midnight))
        XCTAssertFalse(report.speech(at: midnight)?.contains("Сегодня от") ?? true)
    }

    func testInvalidCalendarInputsFailClosed() throws {
        let calendar = Calendar(identifier: .gregorian)
        let record = AlarmRecord(enabled: true)
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let event = BriefEvent(title: "Invalid end", start: now.addingTimeInterval(3600), end: Date(timeIntervalSince1970: .infinity))
        XCTAssertNil(GCalendarWakePlan.make(events: [event], now: now, leadMinutes: 30, calendar: calendar))
        XCTAssertTrue(MorningBrief.make(now: now, calendar: calendar, source: .available([event])).eventLines.isEmpty)
        let sleep = try XCTUnwrap(GSleepPlan.make(wake: now.addingTimeInterval(3600), sleepMinutes: 480, preparationMinutes: 15, now: now))
        for value in [Double.nan, Double.infinity, -Double.infinity, 1e30, -1e30] {
            let invalid = Date(timeIntervalSince1970: value)
            XCTAssertNil(record.nextOccurrence(after: invalid, calendar: calendar))
            XCTAssertTrue(GScheduleProjection.week(in: [record], after: invalid, calendar: calendar).isEmpty)
            XCTAssertNil(GCalendarWakePlan.make(events: [], now: invalid, leadMinutes: 30, calendar: calendar))
            XCTAssertNil(GTimeEngine.minuteFloor(invalid, calendar: calendar))
            if !value.isFinite { XCTAssertEqual(sleep.minutesAvailable(after: invalid), 0) }
        }
    }
}
