import Foundation

/// Versioned, narrow command contract for G Core. No execution or network access.
public struct AlarmCommand: Codable, Equatable, Sendable {
    public enum Repeat: String, Codable, Sendable { case next, tomorrow, weekdays, weekend, daily }
    public let hour: Int
    public let minute: Int
    public let repeatMode: Repeat
    public init(hour: Int, minute: Int = 0, repeatMode: Repeat = .next) { self.hour = hour; self.minute = minute; self.repeatMode = repeatMode }
    public enum Failure: Error, LocalizedError {
        case unsupported, invalidTime, tomorrowNotNext
        public var errorDescription: String? { switch self {
        case .unsupported: "Команда не распознана. Например: будильник на 07:30 по будням."
        case .invalidTime: "Укажите время от 00:00 до 23:59."
        case .tomorrowNotNext: "Завтра в это время — не ближайшее срабатывание. Пока используйте обычный редактор после наступления нужного дня."
        } }
    }
    public func draft(now: Date, calendar: Calendar = .current) throws -> AlarmRecord {
        guard (0..<24).contains(hour), (0..<60).contains(minute) else { throw Failure.invalidTime }
        let days: Set<Weekday>
        switch repeatMode {
        case .next, .tomorrow: days = []
        case .weekdays: days = [.monday,.tuesday,.wednesday,.thursday,.friday]
        case .weekend: days = [.saturday,.sunday]
        case .daily: days = Set(Weekday.allCases)
        }
        let record = AlarmRecord(hour: hour, minute: minute, days: days, enabled: true)
        if repeatMode == .tomorrow {
            guard let next = record.nextOccurrence(after: now, calendar: calendar), let tomorrow = calendar.date(byAdding: .day, value: 1, to: now), calendar.isDate(next, inSameDayAs: tomorrow) else { throw Failure.tomorrowNotNext }
        }
        return record
    }
    public static func parse(_ raw: String) throws -> Self {
        let cleaned = raw.lowercased().trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression).trimmingCharacters(in: CharacterSet(charactersIn: ".!"))
        guard cleaned.utf8.count <= 512 else { throw Failure.unsupported }
        // Replace only complete number words, then let the strict grammar validate the result.
        let hours = ["ноль","один","два","три","четыре","пять","шесть","семь","восемь","девять","десять","одиннадцать","двенадцать","тринадцать","четырнадцать","пятнадцать","шестнадцать","семнадцать","восемнадцать","девятнадцать","двадцать","двадцать один","двадцать два","двадцать три"]
        var normalized = cleaned
        for (number, word) in hours.enumerated().reversed() {
            // Only the hour immediately following an explicit time preposition.
            let pattern = "(?:(?<= на )|(?<= в ))" + word + "(?= |$)"
            normalized = normalized.replacingOccurrences(of: pattern, with: String(number), options: .regularExpression)
        }
        // Explicit morning/evening only; reject contradictory times rather than guess.
        if let match = normalized.range(of: #"[0-9]{1,2}(?::[0-9]{2})? (утра|вечера)(?= |$)"#, options: .regularExpression) {
            let parts = normalized[match].split(separator: " ")
            let clock = parts[0].split(separator: ":")
            guard let h = Int(clock[0]), (1...11).contains(h) else { throw Failure.invalidTime }
            let converted = parts[1] == "вечера" ? (h % 12 + 12) : h % 12
            let time = String(converted) + (clock.count == 2 ? ":" + String(clock[1]) : "")
            normalized.replaceSubrange(match, with: time)
        }
        let pattern = #"^(?:(?:джи|g)[, ]+)?(?:поставь будильник|установи будильник|будильник|разбуди меня) (?:на |в )?(?:(завтра) (?:на |в )?)?([0-9]{1,2})(?::([0-9]{2}))?(?: (по будням|по выходным|каждый день|завтра))?$"#
        guard let regex = try? NSRegularExpression(pattern: pattern), let match = regex.firstMatch(in: normalized, range: NSRange(normalized.startIndex..., in: normalized)) else { throw Failure.unsupported }
        func group(_ index: Int) -> String? { Range(match.range(at: index), in: normalized).map { String(normalized[$0]) } }
        guard let h = group(2).flatMap(Int.init) else { throw Failure.invalidTime }
        let m = group(3).flatMap(Int.init) ?? 0
        guard (0..<24).contains(h), (0..<60).contains(m) else { throw Failure.invalidTime }
        let suffix = group(4)
        if group(1) != nil && suffix != nil { throw Failure.unsupported }
        let mode: Repeat
        switch suffix { case "по будням": mode = .weekdays; case "по выходным": mode = .weekend; case "каждый день": mode = .daily; case "завтра": mode = .tomorrow; default: mode = group(1) == nil ? .next : .tomorrow }
        return Self(hour: h, minute: m, repeatMode: mode)
    }
}
