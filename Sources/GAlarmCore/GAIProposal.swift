import Foundation

/// Untrusted model output is a suggestion, not an instruction to the alarm service.
public enum GAIProposal {
    public static func validateInput(_ raw: String) throws {
        do { try GCoreRequest.validateRawText(raw) }
        catch { throw AlarmCommand.Failure.unsupported }
    }
    /// An ephemeral proposal is bound to the exact input and observed store revision.
    /// No persistence, timer, network or alarm execution capability.
    public struct Review: Equatable, Sendable {
        public let text: String
        public let source: String
        public let requestID: UUID
        public let storeRevision: UInt64
        public let createdAt: Date
        public let uptime: TimeInterval
        public static let lifetime: TimeInterval = 300
        public init(text: String, source: String, requestID: UUID, storeRevision: UInt64,
                    createdAt: Date, uptime: TimeInterval) throws {
            self.text = try GAIProposal.validate(text, source: source)
            guard GTimeEngine.supports(createdAt), uptime.isFinite, uptime >= 0 else {
                throw AlarmCommand.Failure.unsupported
            }
            self.source = source; self.requestID = requestID; self.storeRevision = storeRevision
            self.createdAt = createdAt; self.uptime = uptime
        }
        public func isCurrent(source: String, requestID: UUID, storeRevision: UInt64,
                              now: Date, uptime currentUptime: TimeInterval) -> Bool {
            let elapsed = currentUptime - uptime, wall = now.timeIntervalSince(createdAt)
            return self.source == source && self.requestID == requestID && self.storeRevision == storeRevision
                && GTimeEngine.supports(now) && elapsed.isFinite && elapsed >= 0 && elapsed < Self.lifetime
                && wall.isFinite && wall >= 0 && wall < Self.lifetime
        }
    }
    public static func validate(_ raw: String) throws -> String {
        try validateInput(raw)
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        _ = try GCoreRequest(text: text).interpret()
        return text
    }
    /// For an already understood source, never let a model change its intent.
    /// An unsupported source remains an untrusted proposal requiring explicit user review.
    public static func validate(_ raw: String, source: String) throws -> String {
        try validateInput(source)
        let text = try validate(raw)
        if let expected = try? GCoreRequest(text: source).interpret() {
            guard try GCoreRequest(text: text).interpret() == expected else {
                throw AlarmCommand.Failure.unsupported
            }
        }
        return text
    }
}
