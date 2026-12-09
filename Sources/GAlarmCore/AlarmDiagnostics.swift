import Foundation

/// A read-only observation. No scheduling, cancellation, archive writes or permissions.
public struct AlarmDiagnostics: Equatable, Sendable {
    public typealias State = GGuardian.State
    public let state: State
    public let checkedAt: Date
    public let saved: Int
    public let enabled: Int
    public let missing: Int?
    public let unexpected: Int?
    public let disabledButScheduled: Int?
    public let countdownUnavailable: Bool
    private let observedRecords: [AlarmRecord]
    public func matches(records: [AlarmRecord]) -> Bool {
        observedRecords.sorted { $0.id.uuidString < $1.id.uuidString } == records.sorted { $0.id.uuidString < $1.id.uuidString }
    }
    public var consistent: Bool { state == .verified && !countdownUnavailable }
    public static func inspect(snapshot: AlarmSnapshot, archiveOK: Bool, busy: Bool, authorized: Bool, first: Set<UUID>?, second: Set<UUID>?, activitiesEnabled: Bool, now: Date = .now) -> Self {
        let expected = Set(snapshot.records.filter(\.enabled).map(\.id))
        let known = Set(snapshot.records.map(\.id))
        let countdown = !activitiesEnabled && snapshot.records.contains { $0.enabled && AlarmCountdownPolicy(record:$0).needsLiveActivity }
        func report(_ state: State, _ ids: Set<UUID>? = nil) -> Self {
            Self(state: state, checkedAt: now, saved: snapshot.records.count, enabled: expected.count,
                 missing: ids.map { expected.subtracting($0).count },
                 unexpected: ids.map { $0.subtracting(known).count },
                 disabledButScheduled: ids.map { $0.intersection(known.subtracting(expected)).count },
                 countdownUnavailable: countdown, observedRecords: snapshot.records)
        }
        let state = GGuardian.assess(busy: busy, archiveOK: !busy && archiveOK && (try? snapshot.validate()) != nil,
                                    authorized: authorized, observationsAvailable: first != nil && second != nil,
                                    stable: first == second, pending: snapshot.pending != nil, matches: first == expected)
        return report(state, state == .verified || state == .mismatch ? first : nil)
    }
}
