import XCTest
import Foundation
@testable import GAlarmCore

final class GIntelligenceTests: XCTestCase {
    private var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(secondsFromGMT: 0)!
        return c
    }
    private var now: Date { calendar.date(from: DateComponents(year: 2026, month: 12, day: 7, hour: 6))! }
    private func report(_ records: [AlarmRecord], minutes: Int = 480, preparation: Int = 15, at date: Date? = nil, in zone: Calendar? = nil) -> GIntelligence.Report? {
        GIntelligence.assess(records: records, sleepMinutes: minutes, preparationMinutes: preparation, now: date ?? now, calendar: zone ?? calendar)
    }
    func testOneSnapshotDrivesPlanAndWeek() throws {
        let records = [AlarmRecord(hour: 7, days: Set(Weekday.allCases), enabled: true), AlarmRecord(hour: 8, enabled: true), AlarmRecord(hour: 6, enabled: false)]
        let result = try XCTUnwrap(report(records))
        XCTAssertEqual(result.plan?.wake, result.week.days.first?.wake)
        XCTAssertEqual(result.week.daysWithMultipleAlarms, 1)
        XCTAssertEqual(result.hints, [.timeShort(minutes: 435), .multipleAlarms(days: 1)])
    }
    func testNoEnabledAlarmNotInvalidObservation() throws {
        let result = try XCTUnwrap(report([AlarmRecord(enabled: false)]))
        XCTAssertNil(result.plan)
        XCTAssertEqual(result.hints, [.noAlarm])
        XCTAssertEqual(result.week.days.count, 7)
        XCTAssertNil(report([], minutes: 0))
        XCTAssertNil(report([], preparation: 61))
        XCTAssertNil(report([], at: Date(timeIntervalSince1970: .infinity)))
    }
    func testInvalidAndAliasedRecordsFailClosed() {
        let alarm = AlarmRecord(hour: 7, enabled: true)
        XCTAssertNil(report([alarm, alarm]))
        XCTAssertNil(report([AlarmRecord(hour: 24, enabled: true)]))
        XCTAssertNil(report([AlarmRecord(label: " ", enabled: false)]))
        let alias = AlarmRecord(hour: 8, enabled: true, creationID: alarm.id)
        XCTAssertNil(report([alarm, alias]))
    }
    func testNextOutsideSevenCivilDaysStillHasPlan() throws {
        let monday = calendar.date(from: DateComponents(year: 2026, month: 12, day: 7, hour: 8))!
        let result = try XCTUnwrap(report([AlarmRecord(hour: 7, days: [.monday], enabled: true)], at: monday))
        XCTAssertNotNil(result.plan)
        XCTAssertEqual(result.week.daysWithAlarms, 0)
        XCTAssertEqual(result.hints, [.planned])
    }
    func testDSTProjectionMatchesExistingEngine() throws {
        var c = calendar
        c.timeZone = try XCTUnwrap(TimeZone(identifier: "Europe/Berlin"))
        let date = try XCTUnwrap(c.date(from: DateComponents(year: 2026, month: 3, day: 28, hour: 22)))
        let records = [AlarmRecord(hour: 7, days: Set(Weekday.allCases), enabled: true)]
        let result = try XCTUnwrap(report(records, at: date, in: c))
        XCTAssertEqual(result.plan?.wake, UpcomingAlarm.next(in: records, after: date, calendar: c)?.date)
        XCTAssertEqual(result.week.days.count, 7)
    }
    func testExplicitIntentCannotBeRewrittenByModel() throws {
        XCTAssertEqual(try GAIProposal.validate("будильник на 07:30 по будням", source: "Джи, разбуди меня в семь тридцать по будням"), "будильник на 07:30 по будням")
        for (source, output) in [
            ("будильник на 07:30 по будням", "будильник на 07:30 каждый день"),
            ("будильник на 07:30", "будильник на 08:30"),
            ("выключи будильник на 07:30", "включи будильник на 07:30"),
            ("когда следующий будильник", "будильник на 07:30"),
            ("перенеси будильник с 07:30 на 08:30", "перенеси будильник с 06:30 на 08:30")
        ] { XCTAssertThrowsError(try GAIProposal.validate(output, source: source)) }
    }
    func testRawBoundariesBeforeTrimming() {
        for raw in ["\nбудильник на 07:30", "будильник на 07:30\r", "будильник на 07:30\u{2028}", "будильник на 07:30\u{0000}", String(repeating: " ", count: 512) + "будильник на 07:30"] {
            XCTAssertThrowsError(try GAIProposal.validate(raw))
            XCTAssertThrowsError(try GAIProposal.validate("будильник на 07:30", source: raw))
        }
    }
    func testUnsupportedInputCanOnlyProduceAReviewedSuggestion() throws {
        XCTAssertEqual(try GAIProposal.validate("будильник на 07:30", source: "можно разбудить меня в половине восьмого"), "будильник на 07:30")
        XCTAssertThrowsError(try GAIProposal.validate("удали все будильники", source: "почисти список"))
    }
    func testStressInvalidObservationsAndModelOutput() {
        for i in 0..<1000 {
            XCTAssertNil(report([], minutes: -i - 1))
            XCTAssertThrowsError(try GAIProposal.validate("будильник на 07:30\n\(i)"))
        }
        let original = [AlarmRecord(hour: 7, days: Set(Weekday.allCases), enabled: true)]
        let saved = original
        for i in 0..<32 { XCTAssertNotNil(report(original, at: now.addingTimeInterval(Double(i * 60)))) }
        XCTAssertEqual(original, saved)
    }

    func testAllCommandRoutesRejectRawSeparators() {
        for raw in ["выключи\nбудильник на 07:30", "перенеси будильник с 07:30\u{2028}на 08:00", "когда\tследующий будильник", "проверь будильники\r", "\nбудильник на 07:30", "будильник на 07:30\u{0000}"] {
            XCTAssertThrowsError(try GCoreRequest(text: raw).interpret(), raw)
        }
        XCTAssertThrowsError(try AlarmCommand.parse("будильник на 07:30\u{2028}по будням"))
        let context = GCoreDraftContext(command: .init(hour: 7), preparedAt: now)
        XCTAssertThrowsError(try context.refine("по\u{2028}будням", now: now))
    }
    func testProposalReviewExactBindingAndExpiry() throws {
        let id = UUID(), source = "будильник на 07:30"
        let review = try GAIProposal.Review(text: source, source: source, requestID: id, storeRevision: 7, createdAt: now, uptime: 100)
        XCTAssertTrue(review.isCurrent(source: source, requestID: id, storeRevision: 7, now: now, uptime: 100))
        XCTAssertFalse(review.isCurrent(source: source + " ", requestID: id, storeRevision: 7, now: now, uptime: 100))
        XCTAssertFalse(review.isCurrent(source: source, requestID: UUID(), storeRevision: 7, now: now, uptime: 100))
        XCTAssertFalse(review.isCurrent(source: source, requestID: id, storeRevision: 8, now: now, uptime: 100))
        XCTAssertFalse(review.isCurrent(source: source, requestID: id, storeRevision: 7, now: now.addingTimeInterval(-1), uptime: 101))
        XCTAssertFalse(review.isCurrent(source: source, requestID: id, storeRevision: 7, now: now, uptime: 99))
        XCTAssertFalse(review.isCurrent(source: source, requestID: id, storeRevision: 7, now: now, uptime: 400))
        XCTAssertFalse(review.isCurrent(source: source, requestID: id, storeRevision: 7, now: now.addingTimeInterval(300), uptime: 101))
        XCTAssertFalse(review.isCurrent(source: source, requestID: id, storeRevision: 7, now: now, uptime: .nan))
        XCTAssertThrowsError(try GAIProposal.Review(text: source, source: source, requestID: id, storeRevision: 7, createdAt: now, uptime: .infinity))
    }
    func testReadSleepMatchesAssessmentAndRejectsBadPreferences() throws {
        let records = [AlarmRecord(hour: 7, enabled: true)]
        let ids = Set(records.map(\.id))
        let diagnostics = AlarmDiagnostics.inspect(snapshot: AlarmSnapshot(records: records), archiveOK: true, busy: false, authorized: true, first: ids, second: ids, activitiesEnabled: true, now: now)
        let request = GCoreReadRequest(query: .sleepPlan)
        XCTAssertEqual(try GCoreReadEngine.respond(to: request, records: records, diagnostics: diagnostics, sleepMinutes: 480, preparationMinutes: 15, now: now, calendar: calendar), .sleep(report(records)?.plan))
        XCTAssertEqual(try GCoreReadEngine.respond(to: request, records: records, diagnostics: diagnostics, sleepMinutes: 0, preparationMinutes: 15, now: now, calendar: calendar), .unavailable(.unstable))
    }
}
