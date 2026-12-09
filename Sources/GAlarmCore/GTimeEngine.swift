import Foundation

/// Pure calendar projection; the system remains responsible for actual AlarmKit
/// delivery. No scheduling, persistence, network, timers or global clock reads.
public enum GTimeEngine {
    // Explicit, generous civil-date domain: UTC Gregorian years 1...9999.
    // Avoid feeding NaN, infinity or unbounded dates into Foundation calendars.
    public static func supports(_ date: Date) -> Bool {
        let t = date.timeIntervalSince1970
        return t.isFinite && t >= -62_135_596_800 && t < 253_402_300_800
    }

    /// Retain the existing Foundation matching and repeated-time policies.
    /// Their result is an estimate, including platform-specific DST behavior.
    public static func nextOccurrence(hour: Int, minute: Int, days: Set<Weekday>,
                                      after now: Date, calendar: Calendar = .current) -> Date? {
        guard supports(now), (0..<24).contains(hour), (0..<60).contains(minute) else { return nil }
        let candidates: [Weekday?] = days.isEmpty ? [nil] : Weekday.ordered.filter { days.contains($0) }.map { Optional($0) }
        return candidates.compactMap { day -> Date? in
            var c = DateComponents()
            c.hour = hour; c.minute = minute; c.second = 0; c.weekday = day?.rawValue
            guard let date = calendar.nextDate(after: now, matching: c, matchingPolicy: .nextTime,
                                               repeatedTimePolicy: .first, direction: .forward),
                  supports(date), date > now else { return nil }
            return date
        }.min()
    }

    public static func dayInterval(containing date: Date, calendar: Calendar = .current) -> DateInterval? {
        guard supports(date), let day = calendar.dateInterval(of: .day, for: date),
              supports(day.start), supports(day.end), day.start <= date, date < day.end else { return nil }
        return day
    }

    /// Enumerate actual consecutive civil days, not 24-hour increments or
    /// assumed local dates. A skipped calendar date is not a fictional day.
    /// An invalid or incomplete horizon is rejected rather than fabricated.
    public static func dayIntervals(from now: Date, count: Int, calendar: Calendar = .current) -> [DateInterval] {
        guard (1...7).contains(count), var day = dayInterval(containing: now, calendar: calendar) else { return [] }
        var result = [day]
        for _ in 1..<count {
            guard let next = dayInterval(containing: day.end, calendar: calendar),
                  next.start == day.end, next.end > day.end else { return [] }
            result.append(next); day = next
        }
        return result
    }

    /// Floor to a local minute using the calendar's actual seconds, preserving
    /// historical offsets and the chosen absolute occurrence of an overlap.
    public static func minuteFloor(_ date: Date, calendar: Calendar = .current) -> Date? {
        guard supports(date) else { return nil }
        let seconds = calendar.component(.second, from: date)
        guard (0..<60).contains(seconds) else { return nil }
        let result = Date(timeIntervalSince1970: floor(date.timeIntervalSince1970) - Double(seconds))
        guard supports(result), result <= date, date.timeIntervalSince(result) < 60 else { return nil }
        return result
    }
}
