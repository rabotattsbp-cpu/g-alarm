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
}
