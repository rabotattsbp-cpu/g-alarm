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
}
