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
}
