import Foundation
public enum WeatherFreshness {
    /// A snapshot is shown only during this foreground freshness window.
    public static func isFresh(observed: Date, now: Date, maxAge: TimeInterval = 1800) -> Bool {
        let age = now.timeIntervalSince(observed)
        return maxAge > 0 && age >= -60 && age <= maxAge
    }
}
