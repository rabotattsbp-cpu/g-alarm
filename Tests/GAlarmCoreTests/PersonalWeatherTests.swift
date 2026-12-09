import Foundation
import XCTest
@testable import GAlarmCore
final class PersonalWeatherTests: XCTestCase {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    func json(time: Double = 1_800_000_000, temperature: Double = 4.2, code: Int = 3, units: String = "°C") -> Data {
        Data("""
        {"current":{"time":\(time),"temperature_2m":\(temperature),"weather_code":\(code)},"current_units":{"temperature_2m":"\(units)"}}
        """.utf8)
    }
    func testURLNoKey() throws { let url = try PersonalWeather.url(latitude: 50, longitude: 8); XCTAssertEqual(url.scheme, "https"); XCTAssertEqual(url.host, "api.open-meteo.com"); XCTAssertFalse(url.absoluteString.contains("apikey")); XCTAssertTrue(url.absoluteString.contains("unixtime")) }
    func testInvalidCoordinates() { XCTAssertThrowsError(try PersonalWeather.url(latitude: 91, longitude: 8)); XCTAssertThrowsError(try PersonalWeather.url(latitude: 50, longitude: .nan)); XCTAssertThrowsError(try PersonalWeather.url(latitude: 0, longitude: -181)) }
    func testValidSnapshot() throws { let weather = try PersonalWeather.decode(json(), now: now); XCTAssertEqual(weather.temperature, 4.2); XCTAssertEqual(weather.description, "Пасмурно"); XCTAssertEqual(weather.observed, now) }
    func testStale() { XCTAssertThrowsError(try PersonalWeather.decode(json(time: 1_799_998_000), now: now)) }
    func testFuture() { XCTAssertThrowsError(try PersonalWeather.decode(json(time: 1_800_000_100), now: now)) }
    func testWrongUnits() { XCTAssertThrowsError(try PersonalWeather.decode(json(units: "°F"), now: now)) }
    func testBadValues() { XCTAssertThrowsError(try PersonalWeather.decode(json(temperature: 500), now: now)); XCTAssertThrowsError(try PersonalWeather.decode(json(code: 101), now: now)) }
    func testMissingFields() { XCTAssertThrowsError(try PersonalWeather.decode(Data("{}".utf8), now: now)) }
    func testUnknownCode() throws { XCTAssertEqual(try PersonalWeather.decode(json(code: 4), now: now).description, "Условия неизвестны") }
}
