import Foundation

/// G Alarm's local, versioned read-only bridge. The request describes an
/// operation, not a trusted caller identity or a permission grant.
public enum GBridge {
    public static let maxRequestBytes = 1024
    public enum Failure: LocalizedError {
        case invalid, inboxBusy
        public var errorDescription: String? {
            switch self {
            case .invalid: "Запрос G Bridge не поддерживается."
            case .inboxBusy: "Предыдущая команда ещё не обработана. Откройте G Alarm и повторите запрос."
            }
        }
    }

    public struct Request: Codable, Equatable, Sendable {
        public let version: Int
        public let destination: String
        public let operation: String
        public let query: GCoreReadRequest.Query
        public init(query: GCoreReadRequest.Query) {
            version = 1; destination = "GAlarm"; operation = "read"; self.query = query
        }
        public func validate() throws {
            guard version == 1, destination == "GAlarm", operation == "read" else { throw Failure.invalid }
        }
        public func localRequest() throws -> GCoreReadRequest {
            try validate()
            return GCoreReadRequest(query: query)
        }
        // Only fixed read-only phrases may reach the existing command inbox.
        // Never forward arbitrary external text to the draft parser.
        public func localCommand() throws -> String {
            try validate()
            switch query {
            case .alarmSummary: return "сколько будильников"
            case .sleepPlan: return "план сна"
            case .diagnostics: return "диагностика будильников"
            }
        }
    }

    /// One in-memory handoff. Delay or clock reversal invalidates the launch,
    /// not the underlying read contract. Never persists or grants authority.
    public struct Handoff: Equatable, Sendable {
        public static let lifetime: TimeInterval = 30
        public let request: Request
        public let createdAt: Date
        public let uptime: TimeInterval
        public init(request: Request, createdAt: Date, uptime: TimeInterval) throws {
            try request.validate()
            guard GTimeEngine.supports(createdAt), uptime.isFinite, uptime >= 0 else { throw Failure.invalid }
            self.request = request; self.createdAt = createdAt; self.uptime = uptime
        }
        public func isCurrent(now: Date, uptime currentUptime: TimeInterval) -> Bool {
            let wall = now.timeIntervalSince(createdAt), elapsed = currentUptime - uptime
            return GTimeEngine.supports(now) && wall.isFinite && elapsed.isFinite
                && wall >= 0 && wall < Self.lifetime && elapsed >= 0 && elapsed < Self.lifetime
        }
    }

    public static func encode(_ request: Request) throws -> Data {
        try request.validate()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let bytes = try encoder.encode(request)
        guard bytes.count <= maxRequestBytes else { throw Failure.invalid }
        return bytes
    }
    public static func decode(_ bytes: Data) throws -> Request {
        guard !bytes.isEmpty, bytes.count <= maxRequestBytes else { throw Failure.invalid }
        // Unknown fields are not an extensibility/authority mechanism in v1.
        guard let object = try? JSONSerialization.jsonObject(with: bytes),
              let fields = object as? [String: Any],
              Set(fields.keys) == Set(["version", "destination", "operation", "query"]) else { throw Failure.invalid }
        let request = try JSONDecoder().decode(Request.self, from: bytes)
        try request.validate()
        return request
    }

    /// The typed result is for the local G Alarm UI only; it is not an exported
    /// response, a live system guarantee or authorization to mutate alarms.
    public static func read(_ request: Request, records: [AlarmRecord],
                            diagnostics: AlarmDiagnostics, sleepMinutes: Int,
                            preparationMinutes: Int, now: Date,
                            calendar: Calendar = .current) throws -> GCoreReadResult {
        try GCoreReadEngine.respond(to: request.localRequest(), records: records,
                                    diagnostics: diagnostics, sleepMinutes: sleepMinutes,
                                    preparationMinutes: preparationMinutes, now: now, calendar: calendar)
    }
}
