import Foundation

public enum DayPeriod: String, Sendable {
    case night, morning, day, evening
    public static func at(_ date: Date, calendar: Calendar = .current) -> Self {
        guard GTimeEngine.supports(date) else { return .night }
        return switch calendar.component(.hour, from: date) {
        case 5..<12: .morning
        case 12..<18: .day
        case 18..<23: .evening
        default: .night
        }
    }
    public var greeting: String {
        switch self { case .night: "Доброй ночи"; case .morning: "Доброе утро"; case .day: "Добрый день"; case .evening: "Добрый вечер" }
    }
    public var symbol: String {
        switch self { case .night: "moon.stars.fill"; case .morning: "sunrise.fill"; case .day: "sun.max.fill"; case .evening: "sunset.fill" }
    }
}
