/// Coalesces system notifications received during an asynchronous mutation.
/// The caller serializes access on its actor. No polling, timers or unbounded queue.
public struct AlarmSyncGate: Sendable {
    public private(set) var mutating = false
    public private(set) var needsRefresh = false

    public init() {}

    public mutating func beginMutation() -> Bool {
        guard !mutating else { return false }
        mutating = true
        return true
    }

    /// True means the caller may perform a synchronous reconciliation now.
    public mutating func requestRefresh() -> Bool {
        if mutating {
            needsRefresh = true
            return false
        }
        needsRefresh = false
        return true
    }

    /// Do not immediately retry a failed, potentially side-effecting transaction.
    /// Keep a queued event for the next explicit refresh or system notification instead.
    public mutating func finishMutation(allowDeferredRefresh: Bool) -> Bool {
        guard mutating else { return false }
        mutating = false
        guard allowDeferredRefresh, needsRefresh else { return false }
        needsRefresh = false
        return true
    }
}
