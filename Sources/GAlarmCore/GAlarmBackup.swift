import Foundation

/// Portable alarm configuration only, not a system scheduling journal.
public struct GAlarmBackup: Codable, Equatable, Sendable {
    public static let maxBytes = 1_048_576
    public static let maxRecords = 250
    public let version: Int
    public let records: [AlarmRecord]
    public init(records: [AlarmRecord]) throws {
        version = 1; self.records = records
        try validate()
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
        guard version == 1, records.count <= Self.maxRecords,
              records.allSatisfy({ $0.valid && $0.label.utf8.count <= 512 }) else { throw Failure.invalid }
        try AlarmSnapshot(records: records).validate()
    }
    public func encode() throws -> Data {
        try validate()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .prettyPrinted]
        let bytes = try encoder.encode(self)
        guard bytes.count <= Self.maxBytes else { throw Failure.tooLarge }
        return bytes
    }
    public static func decode(_ bytes: Data) throws -> Self {
        guard bytes.count <= maxBytes else { throw Failure.tooLarge }
        let backup = try JSONDecoder().decode(Self.self, from: bytes)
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
        try AlarmSnapshot(records: current.records + result).validate()
        return result
    }
}
