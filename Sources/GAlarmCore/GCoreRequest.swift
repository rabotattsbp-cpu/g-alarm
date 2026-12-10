import Foundation

/// Local, versioned draft-only boundary. It cannot grant permissions or schedule an alarm.
public struct GCoreRequest: Codable, Equatable, Sendable {
    public let version: Int
    public let action: String
    public let text: String
    public init(text: String) { version = 1; action = "alarm.prepare"; self.text = text }
    public enum Intent: Equatable, Sendable { case prepare(AlarmCommand), upcoming, edit(AlarmEditCommand), read(GCoreReadRequest) }
    // Validate the original text, not the normalized interpretation.
    static func validateRawText(_ raw: String, limit: Int = 512) throws {
        guard raw.utf8.count <= limit else { throw Failure.tooLong }
        guard !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              raw.rangeOfCharacter(from: .newlines) == nil,
              raw.rangeOfCharacter(from: .controlCharacters) == nil else { throw Failure.unsupported }
    }
    public func interpret() throws -> Intent {
        guard version == 1, action == "alarm.prepare" else { throw Failure.unsupported }
        try Self.validateRawText(text)
        let query = text.lowercased().trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: ".!?")).replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression).replacingOccurrences(of: #"^(джи|g)[, ]+"#, with: "", options: .regularExpression)
        if ["когда следующий будильник","когда ближайший будильник","во сколько следующий будильник","покажи ближайший будильник","следующий будильник"].contains(query) { return .upcoming }
        if let request = GCoreReadRequest.parse(normalized: query) { return .read(request) }
        if let edit = try AlarmEditCommand.parse(query) { return .edit(edit) }
        return .prepare(try prepare())
    }
    public enum Failure: Error { case unsupported, tooLong }
    public func prepare() throws -> AlarmCommand {
        guard version == 1, action == "alarm.prepare" else { throw Failure.unsupported }
        try Self.validateRawText(text)
        return try AlarmCommand.parse(text)
    }
}
