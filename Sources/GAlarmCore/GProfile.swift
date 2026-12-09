import Foundation

/// Portable, versioned preferences only. No alarm records, permissions, locations, keys or event titles.
public struct GProfile: Codable, Equatable, Sendable {
    public static let maxBytes = 8192
    public let version: Int
    public let kind: String
    public let toneKey: String
    public let snoozeMinutes: Int
    public let sleepMinutes: Int
    public let sleepPreparation: Int
    public let calendarPreparation: Int
    public let travelMinutes: Int
    public let haptics: Bool
    public init(toneKey: String = "", snoozeMinutes: Int = 0, sleepMinutes: Int = 480, sleepPreparation: Int = 15, calendarPreparation: Int = 90, travelMinutes: Int = 0, haptics: Bool = true) {
        version = 1; kind = "GProfile"; self.toneKey = toneKey; self.snoozeMinutes = snoozeMinutes
        self.sleepMinutes = sleepMinutes; self.sleepPreparation = sleepPreparation
        self.calendarPreparation = calendarPreparation; self.travelMinutes = travelMinutes; self.haptics = haptics
    }
    public enum Failure: LocalizedError {
        case invalid
        public var errorDescription: String? { "Некорректный профиль настроек или неподдерживаемая версия." }
    }
    public var alarmDefaults: GAlarmDefaults { GAlarmDefaults(toneKey:toneKey,snoozeMinutes:snoozeMinutes) }
    public var lead: GCalendarLead? { GCalendarLead(preparation:calendarPreparation,travel:travelMinutes) }
    public func validate() throws {
        guard version == 1, kind == "GProfile", toneKey.isEmpty || AlarmTone(rawValue:toneKey) != nil,
              snoozeMinutes == 0 || SnoozeInterval(rawValue:snoozeMinutes) != nil,
              (240...720).contains(sleepMinutes), sleepMinutes % 15 == 0,
              (0...60).contains(sleepPreparation), sleepPreparation % 5 == 0,
              lead != nil else { throw Failure.invalid }
    }
    public func encode() throws -> Data {
        try validate()
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys,.prettyPrinted]
        let bytes = try encoder.encode(self)
        guard bytes.count <= Self.maxBytes else { throw Failure.invalid }
        return bytes
    }
    public static func decode(_ bytes: Data) throws -> Self {
        guard bytes.count <= maxBytes else { throw Failure.invalid }
        let profile = try JSONDecoder().decode(Self.self,from:bytes)
        try profile.validate()
        return profile
    }
}
