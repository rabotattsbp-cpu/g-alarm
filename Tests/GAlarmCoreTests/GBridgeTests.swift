import XCTest
import Foundation
@testable import GAlarmCore

final class GBridgeTests: XCTestCase {
    let now = Date(timeIntervalSince1970: 1796700000)
    private let queries: [GCoreReadRequest.Query] = [.alarmSummary, .sleepPlan, .diagnostics]
    private func diagnostic(_ records: [AlarmRecord], at time: Date? = nil, authorized: Bool = true) -> AlarmDiagnostics {
        let ids = Set(records.filter(\.enabled).map(\.id))
        return AlarmDiagnostics.inspect(snapshot: AlarmSnapshot(records: records), archiveOK: true,
            busy: false, authorized: authorized, first: ids, second: ids, activitiesEnabled: true, now: time ?? now)
    }

    func testRoundTripAndFixedReadOnlyRoutes() throws {
        for query in queries {
            let request = GBridge.Request(query: query)
            let bytes = try GBridge.encode(request)
            XCTAssertLessThanOrEqual(bytes.count, GBridge.maxRequestBytes)
            XCTAssertEqual(try GBridge.decode(bytes), request)
            let local = try request.localRequest()
            XCTAssertEqual(local, GCoreReadRequest(query: query))
            XCTAssertEqual(try GCoreRequest(text: request.localCommand()).interpret(), .read(local))
            XCTAssertTrue(GAlarmRoute.acceptsCommand(try request.localCommand()))
        }
    }

    func testRejectUnknownDestinationVersionOperationAndQuery() {
        for raw in [
            #"{"version":2,"destination":"GAlarm","operation":"read","query":"alarmSummary"}"#,
            #"{"version":1,"destination":"GCalendar","operation":"read","query":"alarmSummary"}"#,
            #"{"version":1,"destination":"GAlarm","operation":"write","query":"alarmSummary"}"#,
            #"{"version":1,"destination":"GAlarm","operation":"read","query":"delete"}"#,
            #"{"version":1,"destination":"GAlarm","operation":"read","query":"будильник на 07:30"}"#,
            #"{"version":1,"destination":"GAlarm","operation":"read","query":"sleepPlan","permission":"all"}"#,
            #"{"version":1,"destination":"GAlarm","operation":"read","query":"diagnostics","text":"удали все"}"#,
            #"{"version":1,"destination":"GAlarm","operation":"read"}"#,
            "[]", "null", ""
        ] {
            XCTAssertThrowsError(try GBridge.decode(Data(raw.utf8)), raw)
        }
    }

    func testValidateEvenWhenDecodedOutsideBridge() throws {
        let raw = #"{"version":2,"destination":"GAlarm","operation":"read","query":"alarmSummary"}"#
        let request = try JSONDecoder().decode(GBridge.Request.self, from: Data(raw.utf8))
        XCTAssertThrowsError(try request.localCommand())
        XCTAssertThrowsError(try request.localRequest())
        XCTAssertThrowsError(try GBridge.encode(request))
        XCTAssertThrowsError(try GBridge.read(request, records: [], diagnostics: diagnostic([]),
            sleepMinutes: 480, preparationMinutes: 15, now: now))
    }

    func testBoundedTransportAndMalformedBytes() throws {
        let bytes = try GBridge.encode(.init(query: .diagnostics))
        var padded = bytes
        padded.append(Data(repeating: 32, count: GBridge.maxRequestBytes - bytes.count))
        XCTAssertNoThrow(try GBridge.decode(padded))
        padded.append(32)
        XCTAssertThrowsError(try GBridge.decode(padded))
        XCTAssertThrowsError(try GBridge.decode(Data([0xff, 0x00, 0xfe])))
    }

    func testReadParityAndNoMutation() throws {
        let records = [AlarmRecord(hour: 7, label: "Private synthetic label", enabled: true), AlarmRecord(hour: 8)]
        let original = records
        let observation = diagnostic(records)
        for query in queries {
            let expected = try GCoreReadEngine.respond(to: .init(query: query), records: records,
                diagnostics: observation, sleepMinutes: 480, preparationMinutes: 15, now: now)
            XCTAssertEqual(try GBridge.read(.init(query: query), records: records, diagnostics: observation,
                sleepMinutes: 480, preparationMinutes: 15, now: now), expected)
        }
        XCTAssertEqual(records, original)
    }

    func testStaleChangedAndDeniedReadDoesNotDiscloseSchedule() throws {
        let records = [AlarmRecord(hour: 7, enabled: true)]
        var modified = records; modified[0].minute = 30
        for query in queries {
            for (current, observation) in [(records, diagnostic(records, at: now.addingTimeInterval(-6))),
                (records, diagnostic(records, at: now.addingTimeInterval(1))), (modified, diagnostic(records))] {
                XCTAssertEqual(try GBridge.read(.init(query: query), records: current, diagnostics: observation,
                    sleepMinutes: 480, preparationMinutes: 15, now: now), .unavailable(.unstable))
            }
        }
        for query in [GCoreReadRequest.Query.alarmSummary, .sleepPlan] {
            XCTAssertEqual(try GBridge.read(.init(query: query), records: records, diagnostics: diagnostic(records, authorized: false),
                sleepMinutes: 480, preparationMinutes: 15, now: now), .unavailable(.permissionMissing))
        }
    }

    func testHandoffExpiresWithoutClockRollbackOrReplayWindowExtension() throws {
        let request = GBridge.Request(query: .diagnostics)
        let handoff = try GBridge.Handoff(request: request, createdAt: now, uptime: 100)
        XCTAssertEqual(handoff.request, request)
        XCTAssertTrue(handoff.isCurrent(now: now, uptime: 100))
        XCTAssertTrue(handoff.isCurrent(now: now.addingTimeInterval(29), uptime: 129))
        XCTAssertFalse(handoff.isCurrent(now: now.addingTimeInterval(30), uptime: 101))
        XCTAssertFalse(handoff.isCurrent(now: now.addingTimeInterval(1), uptime: 130))
        XCTAssertFalse(handoff.isCurrent(now: now.addingTimeInterval(-1), uptime: 101))
        XCTAssertFalse(handoff.isCurrent(now: now, uptime: 99))
        XCTAssertFalse(handoff.isCurrent(now: now, uptime: .nan))
        XCTAssertThrowsError(try GBridge.Handoff(request: request, createdAt: now, uptime: .infinity))
        XCTAssertThrowsError(try GBridge.Handoff(request: request, createdAt: Date(timeIntervalSince1970: .infinity), uptime: 100))
    }
    func testStressBoundedInvalidRequests() throws {
        for index in 0..<1000 {
            let raw = "{\"version\":1,\"destination\":\"GAlarm\",\"operation\":\"write\",\"query\":\"alarmSummary\",\"index\":\(index)}"
            XCTAssertThrowsError(try GBridge.decode(Data(raw.utf8)))
        }
    }
}
