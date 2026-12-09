import Foundation

public struct GCalendarLead: Equatable, Sendable {
    public let preparation: Int
    public let travel: Int
    public var total: Int { preparation + travel }
    public init?(preparation: Int, travel: Int) {
        guard (15...240).contains(preparation), preparation % 15 == 0,
              (0...180).contains(travel), travel % 15 == 0, preparation + travel <= 420 else { return nil }
        self.preparation = preparation; self.travel = travel
    }
}

/// Calendar-based suggestion only. Lead time is selected by the user, never inferred from travel.
public struct GCalendarWakePlan: Equatable, Sendable {
    public let event: BriefEvent
    public let wake: Date
    public let leadMinutes: Int
    public let draft: AlarmRecord?
    public static func make(events: [BriefEvent], now: Date, lead: GCalendarLead, calendar: Calendar = .current) -> Self? {
        calculate(events: events, now: now, leadMinutes: lead.total, calendar: calendar)
    }
    public static func make(events: [BriefEvent], now: Date, leadMinutes: Int, calendar: Calendar = .current) -> Self? {
        guard (15...240).contains(leadMinutes) else { return nil }
        return calculate(events: events, now: now, leadMinutes: leadMinutes, calendar: calendar)
    }
    private static func calculate(events: [BriefEvent], now: Date, leadMinutes: Int, calendar: Calendar) -> Self? {
        guard let tomorrow = calendar.date(byAdding: .day, value: 1, to: now),
              let horizon = calendar.dateInterval(of: .day, for: tomorrow)?.end else { return nil }
        guard let event = events.lazy.filter({ !$0.allDay && $0.start > now && $0.end > $0.start && $0.start < horizon }).min(by: {
            if $0.start != $1.start { return $0.start < $1.start }
            if $0.end != $1.end { return $0.end < $1.end }
            return $0.title < $1.title
        }) else { return nil }
        let target = event.start.addingTimeInterval(-Double(leadMinutes * 60))
        let c = calendar.dateComponents([.hour,.minute], from: target)
        guard let hour = c.hour, let minute = c.minute else { return nil }
        // Floor to a whole minute so the proposed alarm is never later than requested.
        let seconds = calendar.component(.second, from: target)
        let fraction = target.timeIntervalSince1970 - floor(target.timeIntervalSince1970)
        let wake = target.addingTimeInterval(-Double(seconds) - fraction)
        let record = AlarmRecord(hour: hour, minute: minute, label: "Подъём к событию", enabled: true)
        let next = record.nextOccurrence(after: now, calendar: calendar)
        // Relative one-shot scheduling cannot represent an arbitrary future day.
        let draft = wake > now && next.map({ abs($0.timeIntervalSince(wake)) < 0.5 }) == true ? record : nil
        return Self(event: event, wake: wake, leadMinutes: leadMinutes, draft: draft)
    }
    public func matchesConfirmation(_ current: GCalendarWakePlan?) -> Bool {
        guard draft != nil, let current, current.draft != nil else { return false }
        return event == current.event && wake == current.wake && leadMinutes == current.leadMinutes
    }
    public func hasEarlierAlarm(records: [AlarmRecord], now: Date, calendar: Calendar = .current) -> Bool {
        guard wake > now, let day = calendar.dateInterval(of: .day, for: wake) else { return false }
        return records.contains { record in
            GScheduleProjection.occurrence(of: record, on: day, after: now, calendar: calendar).map { $0 <= wake } ?? false
        }
    }
}

/// No background polling. Low power mode further reduces foreground refresh frequency.
public enum GRefreshPolicy {
    public static func weatherInterval(lowPower: Bool, hasCity: Bool) -> TimeInterval? {
        guard hasCity else { return nil }
        return lowPower ? 900 : 300
    }
    public static func shouldRefresh(now: Date, previous: Date?, lowPower: Bool, manual: Bool) -> Bool {
        guard let previous, now >= previous else { return true }
        return now.timeIntervalSince(previous) >= (manual ? 60 : lowPower ? 900 : 300)
    }
}
