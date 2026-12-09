import Foundation

public enum Weekday: Int, Codable, CaseIterable, Sendable {
    case sunday = 1, monday, tuesday, wednesday, thursday, friday, saturday
    public static let ordered: [Self] = [.monday,.tuesday,.wednesday,.thursday,.friday,.saturday,.sunday]
    public var shortTitle: String { ["Вс","Пн","Вт","Ср","Чт","Пт","Сб"][rawValue-1] }
}
public enum SnoozeInterval: Int, Codable, CaseIterable, Sendable {
    case five = 5, ten = 10, fifteen = 15
    public var seconds: TimeInterval { TimeInterval(rawValue * 60) }
    public var title: String { "\(rawValue) мин" }
}
public struct AlarmRecord: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var hour: Int
    public var minute: Int
    public var label: String
    public var days: Set<Weekday>
    public var enabled: Bool
    public var snooze: SnoozeInterval?
    public init(id: UUID = UUID(), hour: Int = 7, minute: Int = 0, label: String = "Будильник", days: Set<Weekday> = [], enabled: Bool = false, snooze: SnoozeInterval? = nil) {
        self.id = id; self.hour = hour; self.minute = minute; self.label = label; self.days = days; self.enabled = enabled; self.snooze = snooze
    }
    public var valid: Bool { (0..<24).contains(hour) && (0..<60).contains(minute) && !label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    public var clockText: String { String(format: "%02d:%02d", hour, minute) }
    public var repeatText: String { days.isEmpty ? "Однократно" : days.count == 7 ? "Каждый день" : Weekday.ordered.filter { days.contains($0) }.map(\.shortTitle).joined(separator: " · ") }
    public func nextOccurrence(after now: Date, calendar: Calendar = .current) -> Date? {
        guard valid else { return nil }
        let candidates: [Weekday?] = days.isEmpty ? [nil] : days.map { Optional($0) }
        return candidates.compactMap { day in
            var c = DateComponents(); c.hour = hour; c.minute = minute; c.second = 0; c.weekday = day?.rawValue
            return calendar.nextDate(after: now, matching: c, matchingPolicy: .nextTime, repeatedTimePolicy: .first, direction: .forward)
        }.min()
    }
}
public enum AlarmArchive {
    public static func encode(_ records: [AlarmRecord]) throws -> Data { try JSONEncoder().encode(records) }
    public static func decode(_ data: Data) throws -> [AlarmRecord] { try JSONDecoder().decode([AlarmRecord].self, from: data) }
}
