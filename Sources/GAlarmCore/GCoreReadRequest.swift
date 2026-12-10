import Foundation

/// Shared, versioned read-only request for future G modules. No system handles, permissions,
/// network, file paths or mutation callbacks are exposed to the request.
public struct GCoreReadRequest: Codable, Equatable, Sendable {
    public enum Module: String, Codable, Sendable { case alarm, sleep, system }
    public enum Query: String, Codable, Sendable {
        case alarmSummary, sleepPlan, diagnostics
        public var module: Module {
            switch self { case .alarmSummary: .alarm; case .sleepPlan: .sleep; case .diagnostics: .system }
        }
        public var title: String {
            switch self { case .alarmSummary: "Будильники"; case .sleepPlan: "План сна"; case .diagnostics: "Диагностика" }
        }
    }
    public let version: Int
    public let module: Module
    public let query: Query
    public init(query: Query) { version = 1; module = query.module; self.query = query }
    public func validate() throws {
        guard version == 1, module == query.module else { throw GCoreRequest.Failure.unsupported }
    }
    public static func parse(normalized text: String) -> Self? {
        switch text {
        case "сколько будильников", "сколько включённых будильников", "сколько включенных будильников", "покажи мои будильники":
            return Self(query: .alarmSummary)
        case "когда мне ложиться спать", "когда ложиться спать", "план сна", "сколько времени на сон":
            return Self(query: .sleepPlan)
        case "проверь будильники", "диагностика будильников", "проверь состояние будильников":
            return Self(query: .diagnostics)
        default: return nil
        }
    }
}
public enum GCoreReadResult: Equatable, Sendable {
    case unavailable(AlarmDiagnostics.State)
    case alarmSummary(saved: Int, enabled: Int, next: UpcomingAlarm?)
    case sleep(GSleepPlan?)
    case diagnostics(AlarmDiagnostics)
}
public enum GCoreReadEngine {
    /// Pure and deterministic given its snapshot; caller owns permission checks.
    public static func respond(to request: GCoreReadRequest, records: [AlarmRecord], diagnostics: AlarmDiagnostics, sleepMinutes: Int, preparationMinutes: Int, now: Date, calendar: Calendar = .current) throws -> GCoreReadResult {
        try request.validate()
        guard GGuardian.isFresh(checkedAt: diagnostics.checkedAt, now: now), diagnostics.matches(records: records) else { return .unavailable(.unstable) }
        if request.query == .diagnostics { return .diagnostics(diagnostics) }
        guard diagnostics.state == .verified else { return .unavailable(diagnostics.state) }
        guard diagnostics.saved == records.count, diagnostics.enabled == records.filter(\.enabled).count,
              (try? AlarmSnapshot(records: records).validate()) != nil else {
            return .unavailable(.unstable)
        }
        switch request.query {
        case .alarmSummary:
            guard GTimeEngine.supports(now) else { return .unavailable(.unstable) }
            let next = UpcomingAlarm.next(in: records, after: now, calendar: calendar)
            guard diagnostics.enabled == 0 || next != nil else { return .unavailable(.unstable) }
            return .alarmSummary(saved: records.count, enabled: diagnostics.enabled, next: next)
        case .sleepPlan:
            guard let report = GIntelligence.assess(records: records, sleepMinutes: sleepMinutes,
                                                    preparationMinutes: preparationMinutes, now: now, calendar: calendar) else { return .unavailable(.unstable) }
            return .sleep(report.plan)
        case .diagnostics: return .diagnostics(diagnostics)
        }
    }
}
