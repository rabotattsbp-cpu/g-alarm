import Foundation

/// A display-only estimate based on saved relative schedules, never a system alarm confirmation.
public struct UpcomingAlarm: Equatable, Sendable {
    public let record: AlarmRecord
    public let date: Date

    public static func next(in records: [AlarmRecord], after now: Date, calendar: Calendar = .current) -> Self? {
        GScheduleProjection.next(in: records, after: now, calendar: calendar)
    }
}

public enum RepeatPreset: CaseIterable, Sendable {
    case once, weekdays, weekend, daily
    public var title: String {
        switch self {
        case .once: "Один раз"
        case .weekdays: "Будни"
        case .weekend: "Выходные"
        case .daily: "Каждый день"
        }
    }
    public var days: Set<Weekday> {
        switch self {
        case .once: []
        case .weekdays: [.monday,.tuesday,.wednesday,.thursday,.friday]
        case .weekend: [.saturday,.sunday]
        case .daily: Set(Weekday.allCases)
        }
    }
}
