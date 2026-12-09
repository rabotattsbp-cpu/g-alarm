import Foundation

/// Estimates the first saved wake time for each of the next seven calendar days.
/// One-shot records contribute only their next occurrence, not a fictional daily repeat.
public struct GSleepWeek: Equatable, Sendable {
    public struct Day: Equatable, Sendable, Identifiable {
        public let date: Date
        public let wake: Date?
        public let alarmCount: Int
        public var id: Date { date }
    }
    public let days: [Day]
    public var daysWithAlarms: Int { days.filter { $0.wake != nil }.count }
    public var daysWithMultipleAlarms: Int { days.filter { $0.alarmCount > 1 }.count }
    public static func make(records: [AlarmRecord], now: Date, calendar: Calendar = .current) -> Self {
        let days = GScheduleProjection.week(in: records, after: now, calendar: calendar).map {
            Day(date: $0.interval.start, wake: $0.earliest, alarmCount: $0.count)
        }
        return Self(days: days)
    }
}

/// Transparent local suggestions, not sleep measurements or medical recommendations.
public enum GIntelligence {
    public enum Hint: Equatable, Sendable {
        case noAlarm, timeShort(minutes: Int), multipleAlarms(days: Int), planned
    }
    public static func hints(plan: GSleepPlan?, week: GSleepWeek, now: Date) -> [Hint] {
        var result: [Hint] = []
        if let plan {
            let missing = plan.sleepMinutes - plan.minutesAvailable(after: now)
            if missing > 0 { result.append(.timeShort(minutes: missing)) } else { result.append(.planned) }
        } else { result.append(.noAlarm) }
        if week.daysWithMultipleAlarms > 0 { result.append(.multipleAlarms(days: week.daysWithMultipleAlarms)) }
        return result
    }
}
