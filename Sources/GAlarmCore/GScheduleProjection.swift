import Foundation

/// Shared read-only schedule projection. Never calls AlarmKit or mutates a record.
/// Calendar arithmetic, rather than a fixed 24-hour duration, handles DST days.
public enum GScheduleProjection {
    public static func next(in records: [AlarmRecord], after now: Date, calendar: Calendar = .current) -> UpcomingAlarm? {
        var best: UpcomingAlarm?
        for record in records where record.enabled {
            guard let date = record.nextOccurrence(after: now, calendar: calendar) else { continue }
            if let current = best {
                if date > current.date { continue }
                if date == current.date && record.id.uuidString >= current.record.id.uuidString { continue }
            }
            best = UpcomingAlarm(record: record, date: date)
        }
        return best
    }

    /// The one-shot date is always calculated relative to the original observation.
    /// A repeating alarm is projected at most once per calendar day.
    public static func occurrence(of record: AlarmRecord, on day: DateInterval, after now: Date, calendar: Calendar = .current) -> Date? {
        guard record.enabled, day.end > now else { return nil }
        let anchor = record.days.isEmpty ? now : max(now, day.start.addingTimeInterval(-1))
        guard let date = record.nextOccurrence(after: anchor, calendar: calendar),
              date >= day.start, date < day.end else { return nil }
        return date
    }

    public struct Day: Equatable, Sendable {
        public let interval: DateInterval
        public let earliest: Date?
        public let count: Int
    }

    /// Project each alarm forward by actual occurrences, not every possible weekday
    /// on every calendar day. A sparse weekly alarm is evaluated only when needed.
    public static func week(in records: [AlarmRecord], after now: Date, calendar: Calendar = .current) -> [Day] {
        let start = calendar.startOfDay(for: now)
        let intervals = (0..<7).compactMap { offset -> DateInterval? in
            guard let day = calendar.date(byAdding: .day, value: offset, to: start) else { return nil }
            return calendar.dateInterval(of: .day, for: day)
        }
        var earliest = [Date?](repeating: nil, count: intervals.count)
        var counts = [Int](repeating: 0, count: intervals.count)
        for record in records where record.enabled {
            var next = record.nextOccurrence(after: now, calendar: calendar)
            for (index, day) in intervals.enumerated() {
                guard let date = next else { break }
                if date >= day.end { continue }
                // If calendar arithmetic returned an unexpected date, stop rather than invent a signal.
                guard date >= day.start else { break }
                counts[index] += 1
                if earliest[index].map({ date < $0 }) ?? true { earliest[index] = date }
                if record.days.isEmpty { break }
                if index + 1 < intervals.count {
                    next = record.nextOccurrence(after: day.end.addingTimeInterval(-1), calendar: calendar)
                }
            }
        }
        return intervals.enumerated().map { index, interval in Day(interval: interval, earliest: earliest[index], count: counts[index]) }
    }
}
