import Foundation
import XCTest
@testable import GAlarmCore
final class WeatherReportTests: XCTestCase {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let place = WeatherPlace(name: "Тест", latitude: 50, longitude: 8)
    func payload(lo: Int = 0, hi: Int = 8, chance: Int = 40, zone: String = "UTC") -> Data {
        let start = floor(now.timeIntervalSince1970 / 86400) * 86400
        return Data("""
        {"timezone":"\(zone)","current":{"time":1800000000,"temperature_2m":4,"weather_code":3},"current_units":{"temperature_2m":"°C"},"daily_units":{"temperature_2m_min":"°C","temperature_2m_max":"°C","precipitation_probability_max":"%"},"daily":{"time":[\(start)],"temperature_2m_min":[\(lo)],"temperature_2m_max":[\(hi)],"precipitation_probability_max":[\(chance)],"sunrise":[\(start+21600)],"sunset":[\(start+64800)]}}
        """.utf8)
    }
    func testForecastAndSpeech() throws {
        let report = try WeatherReport.decode(payload(), place: place, now: now)
        XCTAssertEqual(report.forecast?.maximum, 8)
        XCTAssertEqual(report.forecast?.precipitationChance, 40)
        XCTAssertNotNil(report.forecast?.sunrise)
        XCTAssertTrue(report.speech(at: now)?.contains("40 процентов") == true)
        XCTAssertNil(report.speech(at: now.addingTimeInterval(1801)))
    }
    func testMalformedForecastKeepsCurrent() throws {
        let report = try WeatherReport.decode(payload(lo: 9, hi: 8), place: place, now: now)
        XCTAssertNil(report.forecast)
        XCTAssertEqual(report.current.temperature, 4)
    }
    func testOptionalProbabilityRejected() throws { XCTAssertNil(try DayForecast.decode(payload(chance: 101), now: now).precipitationChance) }
    func testWrongTimezoneRejected() { XCTAssertThrowsError(try DayForecast.decode(payload(zone: "invalid"), now: now)) }
    func testInvalidPlace() { XCTAssertFalse(WeatherPlace(name: "", latitude: 100, longitude: 0).valid) }
}
