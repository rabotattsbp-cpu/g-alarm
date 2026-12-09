import Foundation

public struct WeatherPlace: Codable, Equatable, Sendable {
    public let name: String
    public let latitude: Double
    public let longitude: Double
    public init(name: String, latitude: Double, longitude: Double) {
        self.name = name; self.latitude = latitude; self.longitude = longitude
    }
    public var valid: Bool { !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && name.count <= 200 && latitude.isFinite && longitude.isFinite && (-90...90).contains(latitude) && (-180...180).contains(longitude) }
}

public struct DayForecast: Equatable, Sendable {
    public let minimum: Double
    public let maximum: Double
    public let precipitationChance: Int?
    public let sunrise: Date?
    public let sunset: Date?
    public let timezone: TimeZone
    public let day: Date
    public func applies(at now: Date) -> Bool { var calendar = Calendar(identifier: .gregorian); calendar.timeZone = timezone; return calendar.isDate(day, inSameDayAs: now) }
    public var speech: String {
        "Сегодня от \(Int(minimum.rounded())) до \(Int(maximum.rounded())) градусов" + (precipitationChance.map { ", вероятность осадков до \($0) процентов" } ?? "")
    }
    public static func decode(_ data: Data, now: Date) throws -> Self {
        struct Payload: Decodable {
            struct Daily: Decodable {
                let time: [Double]
                let temperature_2m_min: [Double?]
                let temperature_2m_max: [Double?]
                let precipitation_probability_max: [Int?]?
                let sunrise: [Double?]?
                let sunset: [Double?]?
            }
            struct Units: Decodable { let temperature_2m_min: String; let temperature_2m_max: String; let precipitation_probability_max: String? }
            let timezone: String
            let daily: Daily
            let daily_units: Units
        }
        guard data.count <= GWeatherTransport.maxBytes else { throw PersonalWeatherError.invalidResponse }
        let p = try JSONDecoder().decode(Payload.self, from: data)
        guard let zone = TimeZone(identifier: p.timezone), p.daily_units.temperature_2m_min == "°C", p.daily_units.temperature_2m_max == "°C" else { throw PersonalWeatherError.invalidResponse }
        var calendar = Calendar(identifier: .gregorian); calendar.timeZone = zone
        let d = p.daily
        guard let i = d.time.firstIndex(where: { $0.isFinite && calendar.isDate(Date(timeIntervalSince1970: $0), inSameDayAs: now) }), d.temperature_2m_min.indices.contains(i), d.temperature_2m_max.indices.contains(i), let lo = d.temperature_2m_min[i], let hi = d.temperature_2m_max[i], lo.isFinite, hi.isFinite, (-100...70).contains(lo), (-100...70).contains(hi), lo <= hi else { throw PersonalWeatherError.invalidResponse }
        func solar(_ array: [Double?]?) -> Date? {
            guard let array, array.indices.contains(i), let t = array[i], t.isFinite else { return nil }
            let date = Date(timeIntervalSince1970: t)
            return calendar.isDate(date, inSameDayAs: now) ? date : nil
        }
        let probability = d.precipitation_probability_max.flatMap { $0.indices.contains(i) ? $0[i] : nil }.flatMap { (0...100).contains($0) && p.daily_units.precipitation_probability_max == "%" ? $0 : nil }
        return .init(minimum: lo, maximum: hi, precipitationChance: probability, sunrise: solar(d.sunrise), sunset: solar(d.sunset), timezone: zone, day: now)
    }
}
public struct WeatherReport: Equatable, Sendable {
    public let place: WeatherPlace
    public let current: PersonalWeather
    public let forecast: DayForecast?
    public func isFresh(at now: Date) -> Bool { WeatherFreshness.isFresh(observed: current.observed, now: now) }
    public func forecast(at now: Date) -> DayForecast? { guard isFresh(at: now), let forecast, forecast.applies(at: now) else { return nil }; return forecast }
    public func speech(at now: Date) -> String? {
        guard isFresh(at: now) else { return nil }
        return "Погода, \(place.name): \(Int(current.temperature.rounded())) градусов, \(current.description)" + (forecast(at: now).map { ". " + $0.speech } ?? "")
    }
    public static func decode(_ data: Data, place: WeatherPlace, now: Date) throws -> Self {
        guard place.valid else { throw PersonalWeatherError.invalidCoordinates }
        return .init(place: place, current: try PersonalWeather.decode(data, now: now), forecast: try? DayForecast.decode(data, now: now))
    }
}
