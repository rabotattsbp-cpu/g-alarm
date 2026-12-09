import Foundation

/// Local, versioned draft-only boundary. It cannot grant permissions or schedule an alarm.
public struct GCoreRequest: Codable, Equatable, Sendable {
    public let version: Int
    public let action: String
    public let text: String
    public init(text: String) { version = 1; action = "alarm.prepare"; self.text = text }
    public enum Failure: Error { case unsupported, tooLong }
    public func prepare() throws -> AlarmCommand {
        guard version == 1, action == "alarm.prepare" else { throw Failure.unsupported }
        guard text.utf8.count <= 512 else { throw Failure.tooLong }
        return try AlarmCommand.parse(text)
    }
}
