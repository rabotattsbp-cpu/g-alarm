import Foundation

/// Runs a bounded, synchronous recovery against the system adapter.
/// Never schedules alarms or cancels an unknown ID. The caller persists only a confirmed result.
public enum JournalRecovery {
    public struct Outcome: Equatable, Sendable {
        public let snapshot: AlarmSnapshot
        public let unknownIDs: Set<UUID>
    }

    public static func run(
        snapshot: AlarmSnapshot,
        requireAuthorization: () throws -> Void,
        readActiveIDs: () throws -> Set<UUID>,
        cancel: (UUID) throws -> Void
    ) throws -> Outcome {
        try snapshot.validate()
        func read() throws -> Set<UUID> {
            try requireAuthorization()
            let ids = try readActiveIDs()
            try requireAuthorization()
            return ids
        }

        // Retry at most twice, and only if a read-only observation became stale.
        // Once a cancellation is attempted, never repeat it in this invocation.
        for attempt in 0..<3 {
            var plan = try snapshot.recovery(activeIDs: read())
            if plan.cancel != nil {
                plan = try snapshot.recovery(activeIDs: read())
            }
            if let id = plan.cancel {
                try requireAuthorization()
                try cancel(id)
                let ids = try read()
                let result = try plan.confirmedResult(activeIDs: ids)
                return Outcome(snapshot: result, unknownIDs: result.unknownIDs(activeIDs: ids))
            }
            let ids = try read()
            do {
                let result = try plan.confirmedResult(activeIDs: ids)
                return Outcome(snapshot: result, unknownIDs: result.unknownIDs(activeIDs: ids))
            } catch JournalError.systemStateChanged {
                if attempt == 2 { throw JournalError.systemStateChanged }
            }
        }
        throw JournalError.systemStateChanged
    }
}
