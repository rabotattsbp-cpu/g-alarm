import Foundation

public struct BriefEvent: Equatable, Sendable {
    public let title: String
    public let start: Date
    public let end: Date
    public let allDay: Bool
    public init(title: String, start: Date, end: Date, allDay: Bool = false) {
        self.title = title; self.start = start; self.end = end; self.allDay = allDay
    }
}
public enum BriefCalendar: Equatable, Sendable {
    case unavailable, available([BriefEvent])
}
public struct MorningBrief: Equatable, Sendable {
    public let greeting: String
    public let calendarLine: String
    public let eventLines: [String]
    public var speech: String { ([greeting, calendarLine] + eventLines).joined(separator: ". ") + "." }
    public static func make(now: Date, calendar: Calendar = .current, source: BriefCalendar) -> Self {
        let greeting = DayPeriod.at(now, calendar: calendar).greeting
        guard case let .available(events) = source, let day = GTimeEngine.dayInterval(containing: now, calendar: calendar) else {
            return .init(greeting: greeting, calendarLine: "Календарь недоступен", eventLines: [])
        }
        let relevant = events.filter { GTimeEngine.supports($0.start) && GTimeEngine.supports($0.end) && $0.end > $0.start && $0.start < day.end && $0.end > day.start && ($0.allDay || $0.end > now) }.sorted {
            if $0.allDay != $1.allDay { return $0.allDay }
            if $0.start != $1.start { return $0.start < $1.start }
            return $0.title < $1.title
        }
        let lines = relevant.prefix(3).map { event -> String in
            let clean = event.title.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            let title = clean.isEmpty ? "Без названия" : String(clean.prefix(100))
            let c = calendar.dateComponents([.hour,.minute], from: event.start)
            let time = String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
            return (event.allDay ? "Весь день" : event.start < now ? "Уже идёт" : time) + ": " + title
        }
        let count = relevant.count
        return .init(greeting: greeting, calendarLine: count == 0 ? "На оставшуюся часть дня событий нет" : "Событий в календаре: \(count)" + (count > 3 ? ", первые три" : ""), eventLines: lines)
    }
}
