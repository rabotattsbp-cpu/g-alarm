import Foundation

/// A logical save is independent of the system UUID allocated for a replacement.
/// Repeated creation requests can find their record even after its system UUID changes.
public struct AlarmMutation: Equatable, Sendable {
    public let old: AlarmRecord?
    public let candidate: AlarmRecord
    public let unchanged: Bool

    public static func prepare(input: AlarmRecord, existing: Bool, snapshot: AlarmSnapshot,
                               newID: () -> UUID = { UUID() }) throws -> Self {
        try snapshot.validate()
        guard snapshot.pending == nil, input.valid else { throw JournalError.invalidChange }
        let exact = snapshot.records.first { $0.id == input.id }
        let logical = snapshot.records.first { $0.creationKey == input.creationKey }
        let old = existing ? (exact ?? logical) : logical
        if existing && old == nil { throw JournalError.invalidChange }
        if let exact, exact.id != old?.id { throw JournalError.invalidChange }

        if let old {
            var normalized = input
            normalized.id = old.id
            normalized.creationID = old.creationID
            // A retry that already succeeded is a no-op, not another schedule.
            if normalized == old {
                return Self(old: old, candidate: old, unchanged: true)
            }
            // An editor using a retired system ID must not overwrite newer changes.
            if existing && exact == nil { throw JournalError.invalidChange }
            var candidate = normalized
            candidate.id = newID()
            candidate.creationID = old.creationKey
            guard !snapshot.records.contains(where: { $0.id == candidate.id || $0.creationKey == candidate.id }) else {
                throw JournalError.invalidChange
            }
            return Self(old: old, candidate: candidate, unchanged: false)
        }

        var candidate = input
        candidate.creationID = input.creationKey
        guard !snapshot.records.contains(where: { $0.creationKey == candidate.id || $0.id == candidate.creationKey }) else { throw JournalError.invalidChange }
        return Self(old: nil, candidate: candidate, unchanged: false)
    }

    /// A reported scheduling error is not necessarily a failure: the OS may have applied it.
    /// Only a complete, verified journal with the exact intended record proves success.
    public func confirmed(in snapshot: AlarmSnapshot) -> Bool {
        guard snapshot.pending == nil, (try? snapshot.validate()) != nil else { return false }
        return snapshot.records.contains(candidate)
    }
}
