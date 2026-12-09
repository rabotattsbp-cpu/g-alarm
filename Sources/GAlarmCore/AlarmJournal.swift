import Foundation

public enum JournalError: Error, Equatable { case invalidArchive, invalidChange }

/// Written before any system mutation. The old records remain intact until reconciliation.
public struct AlarmChange: Codable, Equatable, Sendable {
    public let oldID: UUID?
    public let replacement: AlarmRecord?
    public init(oldID: UUID?, replacement: AlarmRecord?) {
        self.oldID = oldID; self.replacement = replacement
    }
}

public struct AlarmSnapshot: Codable, Equatable, Sendable {
    public var records: [AlarmRecord]
    public var pending: AlarmChange?
    public init(records: [AlarmRecord] = [], pending: AlarmChange? = nil) {
        self.records = records; self.pending = pending
    }
    public func validate() throws {
        guard records.allSatisfy(\.valid), Set(records.map(\.id)).count == records.count else { throw JournalError.invalidArchive }
        if let p = pending {
            guard p.oldID != nil || p.replacement != nil,
                  p.oldID.map({ id in records.contains { $0.id == id } }) ?? true,
                  p.replacement?.valid ?? true else { throw JournalError.invalidChange }
            if let r = p.replacement {
                guard !records.contains(where: { $0.id == r.id }) else { throw JournalError.invalidChange }
            }
        }
    }
    public func beginning(_ change: AlarmChange) throws -> Self {
        guard pending == nil else { throw JournalError.invalidChange }
        let next = Self(records: records, pending: change); try next.validate(); return next
    }
    /// A replacement is committed only if it exists in the system. Otherwise preserve old data.
    /// An explicit disable/delete is completed on recovery. Unknown alarms are never cancelled.
    public func recovery(activeIDs: Set<UUID>) throws -> RecoveryPlan {
        try validate()
        guard let p = pending else {
            return RecoveryPlan(cancel: nil, result: reconciled(activeIDs: activeIDs))
        }
        var next = records
        var cancel: UUID?
        var remaining = activeIDs
        if let r = p.replacement, r.enabled, !activeIDs.contains(r.id) {
            // Scheduling was not confirmed, or the new one-shot has already fired.
            // Preserve the previous record; for a new alarm retain the entered data disabled.
            if p.oldID == nil { var disabled = r; disabled.enabled = false; next.append(disabled) }
        } else {
            if let old = p.oldID {
                if activeIDs.contains(old) { cancel = old; remaining.remove(old) }
                next.removeAll { $0.id == old }
            }
            if let r = p.replacement { next.append(r) }
        }
        return RecoveryPlan(cancel: cancel, result: Self(records: next).reconciled(activeIDs: remaining))
    }
    private func reconciled(activeIDs: Set<UUID>) -> Self {
        Self(records: records.map { item in var r = item; r.enabled = activeIDs.contains(r.id); return r })
    }
    public func unknownIDs(activeIDs: Set<UUID>) -> Set<UUID> {
        var known = Set(records.map(\.id)); if let r = pending?.replacement { known.insert(r.id) }
        return activeIDs.subtracting(known)
    }
}
public struct RecoveryPlan: Equatable, Sendable {
    public let cancel: UUID?
    public let result: AlarmSnapshot
}

public enum JournalDisk {
    public static func load(from url: URL) throws -> AlarmSnapshot {
        let result = try JSONDecoder().decode(AlarmSnapshot.self, from: Data(contentsOf: url))
        try result.validate(); return result
    }
    public static func save(_ snapshot: AlarmSnapshot, to url: URL) throws {
        try snapshot.validate()
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(snapshot).write(to: url, options: .atomic)
    }
}
