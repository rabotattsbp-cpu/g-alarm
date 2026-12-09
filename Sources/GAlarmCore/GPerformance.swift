import Foundation

/// Optional-work policy only. Never apply to alarm scheduling, recovery or storage.
public enum GPerformance {
    public static func allowsOptionalWork(foreground: Bool, busy: Bool, criticalActivity: Bool) -> Bool {
        foreground && !busy && !criticalActivity
    }
    /// Bounded network retry after failures: 15, 30, then 60 minutes.
    /// No timers, automatic retries or retained user data inside this value type.
    public struct RetryBudget: Sendable, Equatable {
        public private(set) var failures: Int = 0
        private var lastFailure: TimeInterval?
        public init() {}
        public var delay: TimeInterval {
            switch failures { case 0: 0; case 1: 900; case 2: 1800; default: 3600 }
        }
        public mutating func recordFailure(at uptime: TimeInterval) {
            guard uptime.isFinite, uptime >= 0 else { return }
            failures = min(failures + 1, 3)
            lastFailure = uptime
        }
        public mutating func reset() { failures = 0; lastFailure = nil }
        public func allowsAutomaticRetry(at uptime: TimeInterval) -> Bool {
            guard uptime.isFinite, uptime >= 0 else { return false }
            guard let lastFailure else { return true }
            // A monotonic clock reset is unexpected within one process. Fail closed.
            return uptime >= lastFailure && uptime - lastFailure >= delay
        }
    }

    /// Monotonic admission for optional requests only. Manual refresh bypasses
    /// the automatic backoff but never the minimum interval or lifecycle gate.
    public struct RequestBudget: Equatable, Sendable {
        public static let minimumManualInterval: TimeInterval = 30
        public private(set) var lastAttempt: TimeInterval?
        public private(set) var retry = RetryBudget()
        public init() {}

        public mutating func begin(at uptime: TimeInterval, automaticInterval: TimeInterval,
                                   manual: Bool, allowed: Bool) -> Bool {
            guard allowed, uptime.isFinite, uptime >= 0,
                  automaticInterval.isFinite, automaticInterval >= Self.minimumManualInterval else { return false }
            let interval = manual ? Self.minimumManualInterval : automaticInterval
            if let lastAttempt {
                guard uptime >= lastAttempt, uptime - lastAttempt >= interval else { return false }
            }
            guard manual || retry.allowsAutomaticRetry(at: uptime) else { return false }
            lastAttempt = uptime
            return true
        }

        public mutating func failure(at uptime: TimeInterval) {
            guard let lastAttempt, uptime.isFinite, uptime >= lastAttempt else { return }
            retry.recordFailure(at: uptime)
        }

        public mutating func success() { retry.reset() }
        public mutating func reset() { lastAttempt = nil; retry.reset() }
    }

    /// The caller can admit optional work only while the UI and system allow it.
    /// No background work, networking, timers or critical-alarm APIs here.
    public static func allowsOptionalRequest(foreground: Bool, busy: Bool,
                                             criticalActivity: Bool, archiveBlocked: Bool) -> Bool {
        !archiveBlocked && allowsOptionalWork(foreground: foreground, busy: busy, criticalActivity: criticalActivity)
    }
}
