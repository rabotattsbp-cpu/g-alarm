import Foundation

/// Free, non-commercial Open-Meteo endpoint. No account or API key.
public enum PersonalWeatherError: Error { case invalidCoordinates, invalidResponse }
public struct PersonalWeather: Equatable, Sendable {
    public let temperature: Double
    public let code: Int
    public let observed: Date
    public var symbol: String {
        switch code { case 0: "sun.max"; case 1...3: "cloud.sun"; case 45, 48: "cloud.fog"; case 51...67, 80...82: "cloud.rain"; case 71...77, 85, 86: "cloud.snow"; case 95, 96, 99: "cloud.bolt.rain"; default: "cloud" }
    }
    public var description: String {
        switch code { case 0: "Ясно"; case 1, 2: "Переменная облачность"; case 3: "Пасмурно"; case 45, 48: "Туман"; case 51...67, 80...82: "Осадки"; case 71...77, 85, 86: "Снег"; case 95, 96, 99: "Гроза"; default: "Условия неизвестны" }
    }
    public static func url(latitude: Double, longitude: Double) throws -> URL {
        guard latitude.isFinite, longitude.isFinite, (-90...90).contains(latitude), (-180...180).contains(longitude) else { throw PersonalWeatherError.invalidCoordinates }
        var c = URLComponents(); c.scheme = "https"; c.host = "api.open-meteo.com"; c.path = "/v1/forecast"
        c.queryItems = [ .init(name: "latitude", value: String(latitude)), .init(name: "longitude", value: String(longitude)), .init(name: "current", value: "temperature_2m,weather_code"), .init(name: "temperature_unit", value: "celsius"), .init(name: "timeformat", value: "unixtime"), .init(name: "timezone", value: "auto"), .init(name: "daily", value: "temperature_2m_min,temperature_2m_max,precipitation_probability_max,sunrise,sunset"), .init(name: "forecast_days", value: "2") ]
        guard let url = c.url else { throw PersonalWeatherError.invalidCoordinates }; return url
    }
    public static func decode(_ data: Data, now: Date) throws -> Self {
        struct Payload: Decodable {
            struct Current: Decodable { let time: Double; let temperature_2m: Double; let weather_code: Int }
            struct Units: Decodable { let temperature_2m: String }
            let current: Current; let current_units: Units
        }
        guard data.count <= GWeatherTransport.maxBytes else { throw PersonalWeatherError.invalidResponse }
        let payload = try JSONDecoder().decode(Payload.self, from: data)
        let c = payload.current, date = Date(timeIntervalSince1970: c.time)
        guard c.temperature_2m.isFinite, (-100...70).contains(c.temperature_2m), c.weather_code >= 0, c.weather_code <= 99, payload.current_units.temperature_2m == "°C", WeatherFreshness.isFresh(observed: date, now: now) else { throw PersonalWeatherError.invalidResponse }
        return Self(temperature: c.temperature_2m, code: c.weather_code, observed: date)
    }
}
