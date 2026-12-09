import Foundation

/// Shared read-only diagnostic policy. No timers, disk, permissions or system mutation.
public enum GGuardian {
    public enum State: String, Sendable {
        case verified, busy, archiveUnavailable, permissionMissing, systemUnavailable
        case unstable, pendingChange, mismatch
    }
    /// "Verified" describes matching observations, not proof of actual execution.
    public static func assess(busy: Bool, archiveOK: Bool, authorized: Bool,
                              observationsAvailable: Bool, stable: Bool,
                              pending: Bool, matches: Bool) -> State {
        guard !busy else { return .busy }
        guard archiveOK else { return .archiveUnavailable }
        guard authorized else { return .permissionMissing }
        guard observationsAvailable else { return .systemUnavailable }
        guard stable else { return .unstable }
        guard !pending else { return .pendingChange }
        return matches ? .verified : .mismatch
    }

    /// A diagnostic result is a short-lived observation, not a live health guarantee.
    public static let observationLifetime: TimeInterval = 5

    public static func isFresh(checkedAt: Date, now: Date) -> Bool {
        let age = now.timeIntervalSince(checkedAt)
        return age.isFinite && age >= 0 && age <= observationLifetime
    }

    /// The UI also uses monotonic time and an explicit invalidation revision.
    /// No system clocks are read by this pure value type.
    public struct ObservationStamp: Equatable, Sendable {
        public let revision: UInt64
        public let uptime: TimeInterval
        public let checkedAt: Date

        public init(revision: UInt64, uptime: TimeInterval, checkedAt: Date) {
            self.revision = revision; self.uptime = uptime; self.checkedAt = checkedAt
        }
        public func remaining(at now: TimeInterval) -> TimeInterval {
            guard uptime.isFinite, uptime >= 0, now.isFinite, now >= uptime else { return 0 }
            return max(0, GGuardian.observationLifetime - (now - uptime))
        }
        public func isCurrent(revision: UInt64, uptime now: TimeInterval, date: Date) -> Bool {
            revision == self.revision && remaining(at: now) > 0 && GGuardian.isFresh(checkedAt: checkedAt, now: date)
        }
    }

    /// Bounded, process-local history of observed diagnostic problems.
    /// No alarm IDs, labels, schedule times, files, telemetry or network access.
    public struct History: Equatable, Sendable {
        public static let capacity = 16
        public private(set) var issues: [State] = []
        private var previous: State?
        public init() {}

        public mutating func record(_ state: State) {
            guard state != .busy else { return } // A normal operation is not a failure.
            guard previous != state else { return }
            previous = state
            guard state != .verified else { return }
            if issues.count == Self.capacity { issues.removeFirst() }
            issues.append(state)
        }
        public mutating func clear() { issues.removeAll(); previous = nil }
    }
}
