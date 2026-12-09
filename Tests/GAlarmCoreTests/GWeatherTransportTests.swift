import XCTest
import Foundation
@testable import GAlarmCore

final class GWeatherTransportTests: XCTestCase {
    func testEndpointAllowlist() throws {
        let good=try PersonalWeather.url(latitude:50,longitude:8)
        XCTAssertTrue(GWeatherTransport.accepts(url:good))
        for text in ["http://api.open-meteo.com/v1/forecast","https://api.open-meteo.com.evil.example/v1/forecast","https://api.open-meteo.com:443/v1/forecast","https://user@api.open-meteo.com/v1/forecast","https://api.open-meteo.com/v1/other","https://api.open-meteo.com/v1/forecast#x"] {
            XCTAssertFalse(GWeatherTransport.accepts(url:URL(string:text)),text)
        }
    }
    func testResponseBoundsAndType() throws {
        let url=try PersonalWeather.url(latitude:50,longitude:8)
        XCTAssertTrue(GWeatherTransport.acceptsResponse(url:url,status:200,mime:"application/json",length:-1))
        XCTAssertTrue(GWeatherTransport.acceptsResponse(url:url,status:200,mime:"application/json",length:Int64(GWeatherTransport.maxBytes)))
        XCTAssertFalse(GWeatherTransport.acceptsResponse(url:url,status:200,mime:"application/json",length:Int64(GWeatherTransport.maxBytes+1)))
        XCTAssertFalse(GWeatherTransport.acceptsResponse(url:url,status:302,mime:"application/json",length:1))
        XCTAssertFalse(GWeatherTransport.acceptsResponse(url:url,status:200,mime:"text/html",length:1))
        XCTAssertThrowsError(try PersonalWeather.decode(Data(repeating:32,count:GWeatherTransport.maxBytes+1),now:Date()))
        XCTAssertThrowsError(try DayForecast.decode(Data(repeating:32,count:GWeatherTransport.maxBytes+1),now:Date()))
    }
    func testCityInputBounds() {
        XCTAssertEqual(GWeatherTransport.cityQuery("  Франкфурт, Германия  "),"Франкфурт, Германия")
        XCTAssertNil(GWeatherTransport.cityQuery("  "))
        XCTAssertNil(GWeatherTransport.cityQuery("A\nB"))
        XCTAssertNil(GWeatherTransport.cityQuery(String(repeating:"я",count:129)))
    }
}
