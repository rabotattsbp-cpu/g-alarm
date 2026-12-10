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
    /// One local, validated observation drives the existing plan, week and hints.
    /// No alarm mutation, permission request, telemetry or behavioral inference.
    public struct Report: Equatable, Sendable {
        public let plan: GSleepPlan?
        public let week: GSleepWeek
        public let hints: [Hint]
    }
    public static func assess(records: [AlarmRecord], sleepMinutes: Int, preparationMinutes: Int,
                              now: Date, calendar: Calendar = .current) -> Report? {
        guard GTimeEngine.supports(now), (240...720).contains(sleepMinutes),
              (0...60).contains(preparationMinutes),
              (try? AlarmSnapshot(records: records).validate()) != nil else { return nil }
        // Every enabled record must be projectable; do not silently omit an invalid signal.
        var earliest: Date?
        for record in records where record.enabled {
            guard let date = record.nextOccurrence(after: now, calendar: calendar) else { return nil }
            if earliest.map({ date < $0 }) ?? true { earliest = date }
        }
        let week = GSleepWeek.make(records: records, now: now, calendar: calendar)
        guard week.days.count == 7,
              let lastDay = week.days.last,
              let end = GTimeEngine.dayInterval(containing: lastDay.date, calendar: calendar)?.end else { return nil }
        let projected = week.days.compactMap(\.wake).min()
        if let earliest {
            guard projected == (earliest < end ? earliest : nil),
                  let plan = GSleepPlan.make(wake: earliest, sleepMinutes: sleepMinutes,
                                             preparationMinutes: preparationMinutes, now: now),
                  GTimeEngine.supports(plan.bedtime), GTimeEngine.supports(plan.lightsOut) else { return nil }
            return Report(plan: plan, week: week, hints: hints(plan: plan, week: week, now: now))
        }
        guard projected == nil else { return nil }
        return Report(plan: nil, week: week, hints: hints(plan: nil, week: week, now: now))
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
