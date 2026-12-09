import Foundation

/// Explicit preferences for new alarms only. No passive learning or background execution.
public struct GAlarmDefaults: Equatable, Sendable {
    public let tone: AlarmTone?
    public let snooze: SnoozeInterval?
    public init(tone: AlarmTone? = nil, snooze: SnoozeInterval? = nil) {
        self.tone = tone; self.snooze = snooze
    }
    public init(toneKey: String, snoozeMinutes: Int) {
        tone = AlarmTone(rawValue: toneKey)
        snooze = SnoozeInterval(rawValue: snoozeMinutes)
    }
    public func applying(to draft: AlarmRecord) -> AlarmRecord {
        var next = draft; next.tone = tone; next.snooze = snooze; return next
    }
}
