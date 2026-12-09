import Foundation

/// Strict local interpretation. Resolves exactly one alarm; never guesses or deletes.
public struct AlarmEditCommand: Equatable, Sendable {
    public enum Change: Equatable, Sendable { case time(Int, Int), enabled(Bool) }
    public let hour: Int
    public let minute: Int
    public let change: Change
    public enum Failure: LocalizedError {
        case missing, ambiguous, stale
        public var errorDescription: String? {
            switch self {
            case .missing: "Будильник с таким временем не найден."
            case .ambiguous: "Есть несколько будильников с этим временем. Используйте редактор."
            case .stale: "Будильник изменился. Проверьте команду заново."
            }
        }
    }
    static func parse(_ query: String) throws -> Self? {
        let pattern = #"^(?:перенеси|измени) будильник (?:с|на|в) (.+?) на (.+)$"#
        if let rx = try? NSRegularExpression(pattern: pattern),
           let match = rx.firstMatch(in: query, range: NSRange(query.startIndex..., in: query)),
           let first = Range(match.range(at: 1), in: query), let last = Range(match.range(at: 2), in: query) {
            let from = try clock(String(query[first])), to = try clock(String(query[last]))
            return Self(hour: from.hour, minute: from.minute, change: .time(to.hour, to.minute))
        }
        let togglePattern = #"^(включи|выключи|отключи) будильник (?:на|в) (.+)$"#
        if let rx = try? NSRegularExpression(pattern: togglePattern),
           let match = rx.firstMatch(in: query, range: NSRange(query.startIndex..., in: query)),
           let verb = Range(match.range(at: 1), in: query), let time = Range(match.range(at: 2), in: query) {
            let from = try clock(String(query[time]))
            return Self(hour: from.hour, minute: from.minute, change: .enabled(query[verb] == "включи"))
        }
        return nil
    }
    private static func clock(_ value: String) throws -> AlarmCommand {
        let declined: [(String,String)] = [
            ("двадцати трёх","двадцать три"), ("двадцати трех","двадцать три"), ("двадцати двух","двадцать два"),
            ("двадцати одного","двадцать один"), ("двадцати","двадцать"), ("девятнадцати","девятнадцать"),
            ("восемнадцати","восемнадцать"), ("семнадцати","семнадцать"), ("шестнадцати","шестнадцать"),
            ("пятнадцати","пятнадцать"), ("четырнадцати","четырнадцать"), ("тринадцати","тринадцать"),
            ("двенадцати","двенадцать"), ("одиннадцати","одиннадцать"), ("десяти","десять"),
            ("девяти","девять"), ("восьми","восемь"), ("семи","семь"), ("шести","шесть"),
            ("пяти","пять"), ("четырёх","четыре"), ("четырех","четыре"), ("трёх","три"),
            ("трех","три"), ("двух","два"), ("одного","один"), ("нуля","ноль")
        ]
        var normalized = value
        for (from,to) in declined where value == from || value.hasPrefix(from + " ") {
            normalized = to + value.dropFirst(from.count); break
        }
        let parsed = try AlarmCommand.parse("будильник на " + normalized)
        guard parsed.repeatMode == .next else { throw AlarmCommand.Failure.unsupported }
        return parsed
    }
    public func resolve(in records: [AlarmRecord]) throws -> AlarmRecord {
        let matches = records.filter { $0.hour == hour && $0.minute == minute }
        guard !matches.isEmpty else { throw Failure.missing }
        guard matches.count == 1, let match = matches.first else { throw Failure.ambiguous }
        return match
    }
    public func applying(to record: AlarmRecord) throws -> AlarmRecord {
        guard record.hour == hour, record.minute == minute else { throw Failure.stale }
        var result = record
        switch change {
        case .time(let hour, let minute): result.hour = hour; result.minute = minute
        case .enabled(let enabled): result.enabled = enabled
        }
        guard result.valid else { throw AlarmCommand.Failure.invalidTime }
        return result
    }
}
