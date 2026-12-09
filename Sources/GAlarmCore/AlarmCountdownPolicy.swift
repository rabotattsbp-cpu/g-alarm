import Foundation

public enum IslandLeadTime: Int, Codable, CaseIterable, Sendable {
    case five = 5
    public var seconds: TimeInterval { TimeInterval(rawValue * 60) }
}

/// Display policy only. The system owns countdowns and the actual alarm.
public struct AlarmCountdownPolicy: Equatable, Sendable {
    public let preAlert: TimeInterval?
    public let postAlert: TimeInterval?
    public var needsLiveActivity: Bool { preAlert != nil || postAlert != nil }
    public init(record: AlarmRecord) {
        preAlert = record.islandLeadTime?.seconds
        postAlert = record.snooze?.seconds
    }
}
