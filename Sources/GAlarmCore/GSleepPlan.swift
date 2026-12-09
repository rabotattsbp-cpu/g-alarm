import Foundation

/// Planning only: not a sleep measurement or an alarm mutation.
public struct GSleepPlan: Equatable, Sendable {
    public let wake: Date
    public let bedtime: Date
    public let sleepMinutes: Int
    public let preparationMinutes: Int
    public var lightsOut: Date { wake.addingTimeInterval(-Double(sleepMinutes * 60)) }
    public static func make(wake: Date, sleepMinutes: Int, preparationMinutes: Int, now: Date) -> Self? {
        guard wake.timeIntervalSince1970.isFinite, now.timeIntervalSince1970.isFinite, wake > now, (240...720).contains(sleepMinutes), (0...60).contains(preparationMinutes) else { return nil }
        return Self(wake: wake, bedtime: wake.addingTimeInterval(-Double((sleepMinutes + preparationMinutes) * 60)), sleepMinutes: sleepMinutes, preparationMinutes: preparationMinutes)
    }
    public func minutesAvailable(after now: Date) -> Int {
        guard now.timeIntervalSince1970.isFinite else { return 0 }
        let minutes = floor(wake.timeIntervalSince(now) / 60) - Double(preparationMinutes)
        guard !minutes.isNaN else { return 0 }
        // Clamp in floating point before conversion to avoid Int overflow.
        return Int(max(0, min(Double(sleepMinutes), minutes)))
    }
}
