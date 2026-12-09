import Foundation

/// Portable alarm configuration only, not a system scheduling journal.
public struct GAlarmBackup: Codable, Equatable, Sendable {
    public static let maxBytes = 1_048_576
    public static let maxRecords = 250
    // Legacy limits remain part of the v1 contract; v2 is explicitly marked.
    public static let maxFileBytes = JournalDisk.maxBytes + 1024
    public let version: Int
    public let kind: String?
    public let records: [AlarmRecord]
    public init(records: [AlarmRecord]) throws {
        version = 1; kind = nil; self.records = records
        try validate()
    }
    private init(fullRecords: [AlarmRecord]) throws {
        version = 2; kind = "GAlarmFullBackup"; records = fullRecords
        try validate()
    }

    /// Keep v1 for ordinary exports. Never truncate a valid larger archive.
    public static func forExport(_ snapshot: AlarmSnapshot) throws -> Self {
        guard snapshot.pending == nil else { throw JournalError.invalidChange }
        try snapshot.validate()
        if let legacy = try? Self(records: snapshot.records), (try? legacy.encode()) != nil {
            return legacy
        }
        let full = try Self(fullRecords: snapshot.records)
        _ = try full.encode()
        return full
    }

    public enum Failure: LocalizedError {
        case invalid, tooLarge
        public var errorDescription: String? {
            switch self {
            case .invalid: "Файл копии не поддерживается или повреждён."
            case .tooLarge: "Копия слишком большая."
            }
        }
    }
    public func validate() throws {
        switch version {
        case 1:
            guard kind == nil, records.count <= Self.maxRecords,
                  records.allSatisfy({ $0.valid && $0.label.utf8.count <= 512 }) else { throw Failure.invalid }
        case 2:
            guard kind == "GAlarmFullBackup" else { throw Failure.invalid }
        default: throw Failure.invalid
        }
        let snapshot = AlarmSnapshot(records: records)
        try snapshot.validate()
        if version == 2 {
            guard try JSONEncoder().encode(snapshot).count <= JournalDisk.maxBytes else { throw Failure.tooLarge }
        }
    }
    public func encode() throws -> Data {
        try validate()
        let encoder = JSONEncoder()
        encoder.outputFormatting = version == 1 ? [.sortedKeys, .prettyPrinted] : [.sortedKeys]
        let bytes = try encoder.encode(self)
        guard bytes.count <= (version == 1 ? Self.maxBytes : Self.maxFileBytes) else { throw Failure.tooLarge }
        return bytes
    }
    public static func decode(_ bytes: Data) throws -> Self {
        guard bytes.count <= maxFileBytes else { throw Failure.tooLarge }
        let backup = try JSONDecoder().decode(Self.self, from: bytes)
        if backup.version == 1 && bytes.count > maxBytes { throw Failure.tooLarge }
        try backup.validate()
        return backup
    }
    /// Existing entries remain unchanged. Restored entries receive fresh system IDs and are disabled.
    /// Stable creation keys make repeated imports idempotent.
    public func additions(to current: AlarmSnapshot, newID: () -> UUID = { UUID() }) throws -> [AlarmRecord] {
        try validate(); try current.validate()
        guard current.pending == nil else { throw JournalError.invalidChange }
        let known = Set(current.records.map(\.creationKey))
        var used = Set(current.records.map(\.id)).union(current.records.map(\.creationKey)).union(records.map(\.id)).union(records.map(\.creationKey))
        var result: [AlarmRecord] = []
        for record in records where !known.contains(record.creationKey) {
            var next = record
            let id = newID()
            guard used.insert(id).inserted else { throw Failure.invalid }
            next.id = id; next.creationID = record.creationKey; next.enabled = false
            result.append(next)
        }
        let merged = AlarmSnapshot(records: current.records + result)
        try merged.validate()
        guard try JSONEncoder().encode(merged).count <= JournalDisk.maxBytes else { throw Failure.tooLarge }
        return result
    }
}
