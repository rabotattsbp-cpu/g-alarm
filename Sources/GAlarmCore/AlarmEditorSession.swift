import Foundation

/// Capture creation/edit intent when opening the editor, not from a later mutable list.
public struct AlarmEditorSession: Identifiable, Equatable, Sendable {
    public let initial: AlarmRecord
    public let original: AlarmRecord?
    public var id: UUID { initial.id }
    public init(newRecord: AlarmRecord) { initial = newRecord; original = nil }
    public init(existing: AlarmRecord) { initial = existing; original = existing }
    public var isExisting: Bool { original != nil }
    public func mayDelete(draft: AlarmRecord) -> Bool {
        guard let original, original.id == draft.id else { return false }
        return !original.isProtectedFromDeletion && !draft.isProtectedFromDeletion
    }
    public static func verifyOriginal(_ expected: AlarmRecord, in records: [AlarmRecord]) throws {
        guard records.first(where: { $0.id == expected.id }) == expected else {
            throw AlarmEditCommand.Failure.stale
        }
    }
}
