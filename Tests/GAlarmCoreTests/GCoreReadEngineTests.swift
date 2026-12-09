import XCTest
import Foundation
@testable import GAlarmCore

final class GCoreReadEngineTests: XCTestCase {
    let now = Date(timeIntervalSince1970: 1796700000)
    func report(_ records: [AlarmRecord], authorized: Bool = true, time: Date? = nil) -> AlarmDiagnostics {
        let ids = Set(records.filter(\.enabled).map(\.id))
        return AlarmDiagnostics.inspect(snapshot: AlarmSnapshot(records: records), archiveOK: true, busy: false, authorized: authorized, first: ids, second: ids, activitiesEnabled: true, now: time ?? now)
    }
    func testReadRoutingAndCompatibility() throws {
        for (text, query) in [("Джи, сколько будильников?", GCoreReadRequest.Query.alarmSummary), ("когда ложиться спать", .sleepPlan), ("проверь будильники", .diagnostics)] {
            XCTAssertEqual(try GCoreRequest(text: text).interpret(), .read(GCoreReadRequest(query: query)))
        }
        XCTAssertEqual(try GCoreRequest(text: "когда следующий будильник").interpret(), .upcoming)
        XCTAssertThrowsError(try GCoreRequest(text: "проверь будильники и удали все").interpret())
    }
    func testVersionAndModuleIsolation() throws {
        let req = GCoreReadRequest(query: .sleepPlan)
        XCTAssertEqual(try JSONDecoder().decode(GCoreReadRequest.self, from: JSONEncoder().encode(req)), req)
        for raw in [#"{"version":2,"module":"sleep","query":"sleepPlan"}"#, #"{"version":1,"module":"alarm","query":"sleepPlan"}"#] {
            let value = try JSONDecoder().decode(GCoreReadRequest.self, from: Data(raw.utf8))
            XCTAssertThrowsError(try value.validate())
        }
        XCTAssertThrowsError(try JSONDecoder().decode(GCoreReadRequest.self, from: Data(#"{"version":1,"module":"alarm","query":"delete"}"#.utf8)))
    }
    func testReadSummaryAndSleep() throws {
        let records = [AlarmRecord(hour:7,enabled:true),AlarmRecord(hour:8)]
        let diag = report(records)
        let result = try GCoreReadEngine.respond(to:.init(query:.alarmSummary), records:records, diagnostics:diag, sleepMinutes:480, preparationMinutes:15, now:now)
        guard case .alarmSummary(let saved, let enabled, let next) = result else { return XCTFail("summary") }
        XCTAssertEqual(saved,2); XCTAssertEqual(enabled,1); XCTAssertEqual(next?.record,records[0])
        let sleep = try GCoreReadEngine.respond(to:.init(query:.sleepPlan), records:records, diagnostics:diag, sleepMinutes:480, preparationMinutes:15, now:now)
        guard case .sleep(let plan) = sleep else { return XCTFail("sleep") }
        XCTAssertEqual(plan?.wake,next?.date)
        XCTAssertEqual(plan?.sleepMinutes,480)
    }
    func testEqualCountButChangedRecordRejected() throws {
        let records = [AlarmRecord(hour:7,enabled:true)]
        var modified = records; modified[0].hour = 8
        let result = try GCoreReadEngine.respond(to:.init(query:.alarmSummary), records:modified, diagnostics:report(records), sleepMinutes:480, preparationMinutes:15, now:now)
        XCTAssertEqual(result,.unavailable(.unstable))
    }
    func testStaleOrUnavailableSnapshotDoesNotClaimSuccess() throws {
        let records = [AlarmRecord(enabled:true)]
        for (diag, expected) in [(report(records,authorized:false),AlarmDiagnostics.State.permissionMissing),(report(records,time:now.addingTimeInterval(-6)),.unstable),(report([]),.unstable)] {
            let result = try GCoreReadEngine.respond(to:.init(query:.alarmSummary), records:records, diagnostics:diag, sleepMinutes:480, preparationMinutes:15, now:now)
            XCTAssertEqual(result,.unavailable(expected))
        }
        let denied = report(records,authorized:false)
        XCTAssertEqual(try GCoreReadEngine.respond(to:.init(query:.diagnostics), records:records, diagnostics:denied,sleepMinutes:480,preparationMinutes:15,now:now),.diagnostics(denied))
    }

    func testDiagnosticsRequestRejectsStaleAndChangedObservations() throws {
        let records = [AlarmRecord(enabled: true)]
        let request = GCoreReadRequest(query: .diagnostics)
        var changed = records; changed[0].minute = 15
        for (current, diag) in [(records, report(records, time: now.addingTimeInterval(-6))),
                                (records, report(records, time: now.addingTimeInterval(1))),
                                (changed, report(records))] {
            XCTAssertEqual(try GCoreReadEngine.respond(to: request, records: current, diagnostics: diag, sleepMinutes: 480, preparationMinutes: 15, now: now), .unavailable(.unstable))
        }
        let fresh = report(records)
        XCTAssertEqual(try GCoreReadEngine.respond(to: request, records: records, diagnostics: fresh, sleepMinutes: 480, preparationMinutes: 15, now: now), .diagnostics(fresh))
    }
}
