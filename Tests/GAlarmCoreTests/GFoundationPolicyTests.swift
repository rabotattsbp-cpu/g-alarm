import XCTest
@testable import GAlarmCore

final class GFoundationPolicyTests: XCTestCase {
    func testGuardianRequiresEveryCondition() {
        for mask in 0..<128 {
            func bit(_ n: Int) -> Bool { mask & (1 << n) != 0 }
            let state = GGuardian.assess(busy: bit(0), archiveOK: bit(1), authorized: bit(2),
                                         observationsAvailable: bit(3), stable: bit(4),
                                         pending: bit(5), matches: bit(6))
            let expected: GGuardian.State
            if bit(0) { expected = .busy }
            else if !bit(1) { expected = .archiveUnavailable }
            else if !bit(2) { expected = .permissionMissing }
            else if !bit(3) { expected = .systemUnavailable }
            else if !bit(4) { expected = .unstable }
            else if bit(5) { expected = .pendingChange }
            else { expected = bit(6) ? .verified : .mismatch }
            XCTAssertEqual(state, expected, "mask \(mask)")
        }
    }
    func testOptionalWorkTruthTable() {
        for mask in 0..<8 {
            let foreground = mask & 1 != 0, busy = mask & 2 != 0, alert = mask & 4 != 0
            XCTAssertEqual(GPerformance.allowsOptionalWork(foreground: foreground, busy: busy, criticalActivity: alert), mask == 1)
        }
    }
    func testRetryBoundaryAndReset() {
        var b = GPerformance.RetryBudget()
        XCTAssertTrue(b.allowsAutomaticRetry(at: 0))
        b.recordFailure(at: 100)
        XCTAssertEqual(b.delay, 900)
        XCTAssertFalse(b.allowsAutomaticRetry(at: 999))
        XCTAssertTrue(b.allowsAutomaticRetry(at: 1000))
        b.recordFailure(at: 1000)
        XCTAssertEqual(b.delay, 1800)
        XCTAssertFalse(b.allowsAutomaticRetry(at: 2799))
        XCTAssertTrue(b.allowsAutomaticRetry(at: 2800))
        b.recordFailure(at: 2800)
        XCTAssertEqual(b.delay, 3600)
        XCTAssertFalse(b.allowsAutomaticRetry(at: 6399))
        XCTAssertTrue(b.allowsAutomaticRetry(at: 6400))
        b.reset()
        XCTAssertEqual(b.failures, 0)
        XCTAssertTrue(b.allowsAutomaticRetry(at: 6400))
    }
    func testFailureFloodIsBoundedAndClockInvalidFailsClosed() {
        var b = GPerformance.RetryBudget()
        for i in 0..<10000 { b.recordFailure(at: Double(i)) }
        XCTAssertEqual(b.failures, 3)
        XCTAssertEqual(b.delay, 3600)
        XCTAssertFalse(b.allowsAutomaticRetry(at: 9998))
        XCTAssertFalse(b.allowsAutomaticRetry(at: .nan))
        XCTAssertFalse(b.allowsAutomaticRetry(at: .infinity))
        XCTAssertFalse(b.allowsAutomaticRetry(at: -1))
        b.recordFailure(at: .nan)
        XCTAssertTrue(b.allowsAutomaticRetry(at: 13599))
    }

    func testGuardianFreshnessBoundaries() {
        let date = Date(timeIntervalSince1970: 100)
        let stamp = GGuardian.ObservationStamp(revision: 7, uptime: 100, checkedAt: date)
        XCTAssertTrue(stamp.isCurrent(revision: 7, uptime: 104.9, date: date.addingTimeInterval(4.9)))
        XCTAssertFalse(stamp.isCurrent(revision: 7, uptime: 105, date: date.addingTimeInterval(5)))
        XCTAssertFalse(stamp.isCurrent(revision: 8, uptime: 101, date: date.addingTimeInterval(1)))
        XCTAssertFalse(stamp.isCurrent(revision: 7, uptime: 99, date: date))
        XCTAssertFalse(stamp.isCurrent(revision: 7, uptime: 101, date: date.addingTimeInterval(-1)))
        XCTAssertFalse(stamp.isCurrent(revision: 7, uptime: 101, date: date.addingTimeInterval(6)))
        for invalid in [Double.nan, Double.infinity, -Double.infinity, -1] {
            XCTAssertEqual(stamp.remaining(at: invalid), 0)
            XCTAssertFalse(stamp.isCurrent(revision: 7, uptime: invalid, date: date))
            XCTAssertEqual(GGuardian.ObservationStamp(revision: 7, uptime: invalid, checkedAt: date).remaining(at: 101), 0)
        }
        XCTAssertTrue(GGuardian.isFresh(checkedAt: date, now: date.addingTimeInterval(5)))
        XCTAssertFalse(GGuardian.isFresh(checkedAt: date, now: date.addingTimeInterval(5.001)))
        XCTAssertFalse(GGuardian.isFresh(checkedAt: date, now: date.addingTimeInterval(-1)))
    }

    func testGuardianHistoryDeduplicatesAndRecordsRecurrence() {
        var history = GGuardian.History()
        history.record(.busy); history.record(.verified)
        XCTAssertTrue(history.issues.isEmpty)
        history.record(.mismatch); history.record(.busy); history.record(.mismatch)
        XCTAssertEqual(history.issues, [.mismatch])
        history.record(.verified); history.record(.mismatch)
        XCTAssertEqual(history.issues, [.mismatch, .mismatch])
        history.clear()
        XCTAssertTrue(history.issues.isEmpty)
        history.record(.mismatch)
        XCTAssertEqual(history.issues, [.mismatch])
    }

    func testGuardianHistoryFloodRemainsBounded() {
        var history = GGuardian.History()
        for i in 0..<10000 {
            history.record(i.isMultiple(of: 2) ? .permissionMissing : .archiveUnavailable)
            XCTAssertLessThanOrEqual(history.issues.count, GGuardian.History.capacity)
        }
        XCTAssertEqual(history.issues.count, 16)
        XCTAssertEqual(history.issues.first, .permissionMissing)
        XCTAssertEqual(history.issues.last, .archiveUnavailable)
    }

    func testOptionalRequestGateAllStates() {
        for mask in 0..<16 {
            XCTAssertEqual(GPerformance.allowsOptionalRequest(foreground: mask & 1 != 0,
                busy: mask & 2 != 0, criticalActivity: mask & 4 != 0, archiveBlocked: mask & 8 != 0), mask == 1)
        }
    }

    func testRequestBudgetManualAndAutomaticIntervals() {
        var b = GPerformance.RequestBudget()
        XCTAssertFalse(b.begin(at: 100, automaticInterval: 300, manual: true, allowed: false))
        XCTAssertNil(b.lastAttempt)
        XCTAssertTrue(b.begin(at: 100, automaticInterval: 300, manual: false, allowed: true))
        XCTAssertFalse(b.begin(at: 129, automaticInterval: 300, manual: true, allowed: true))
        XCTAssertTrue(b.begin(at: 130, automaticInterval: 300, manual: true, allowed: true))
        b.success()
        XCTAssertFalse(b.begin(at: 429, automaticInterval: 300, manual: false, allowed: true))
        XCTAssertTrue(b.begin(at: 430, automaticInterval: 300, manual: false, allowed: true))
        XCTAssertFalse(b.begin(at: 1329, automaticInterval: 900, manual: false, allowed: true))
        XCTAssertTrue(b.begin(at: 1330, automaticInterval: 900, manual: false, allowed: true))
    }

    func testRequestBudgetFirstFailureAndExplicitRetry() {
        var b = GPerformance.RequestBudget()
        XCTAssertTrue(b.begin(at: 100, automaticInterval: 300, manual: true, allowed: true))
        b.failure(at: 101)
        XCTAssertEqual(b.retry.failures, 1)
        XCTAssertFalse(b.begin(at: 1000, automaticInterval: 300, manual: false, allowed: true))
        XCTAssertTrue(b.begin(at: 130, automaticInterval: 300, manual: true, allowed: true))
        b.failure(at: 131)
        XCTAssertEqual(b.retry.delay, 1800)
        XCTAssertFalse(b.begin(at: 1930, automaticInterval: 300, manual: false, allowed: true))
        XCTAssertTrue(b.begin(at: 1931, automaticInterval: 300, manual: false, allowed: true))
        b.success()
        XCTAssertEqual(b.retry.failures, 0)
        XCTAssertFalse(b.begin(at: 1932, automaticInterval: 300, manual: true, allowed: true))
    }

    func testRequestBudgetClockAnomaliesAndReset() {
        var b = GPerformance.RequestBudget()
        for bad in [Double.nan, Double.infinity, -1] {
            XCTAssertFalse(b.begin(at: bad, automaticInterval: 300, manual: true, allowed: true))
            XCTAssertFalse(b.begin(at: 100, automaticInterval: bad, manual: false, allowed: true))
        }
        XCTAssertFalse(b.begin(at: 100, automaticInterval: 0, manual: true, allowed: true))
        XCTAssertTrue(b.begin(at: 100, automaticInterval: 300, manual: true, allowed: true))
        b.failure(at: 99)
        XCTAssertEqual(b.retry.failures, 0)
        XCTAssertFalse(b.begin(at: 99, automaticInterval: 300, manual: true, allowed: true))
        b.reset()
        XCTAssertTrue(b.begin(at: 99, automaticInterval: 300, manual: false, allowed: true))
    }

    func testRequestBudgetFloodHasBoundedAdmissions() {
        var b = GPerformance.RequestBudget()
        var admitted = 0
        let start = ProcessInfo.processInfo.systemUptime
        for i in 0..<100000 {
            if b.begin(at: Double(i) / 100, automaticInterval: 300, manual: true, allowed: true) { admitted += 1 }
        }
        XCTAssertEqual(admitted, 34)
        let elapsed = ProcessInfo.processInfo.systemUptime - start
        print("G PERFORMANCE 100000 synthetic optional admissions; accepted=\(admitted); seconds=\(elapsed)")
    }
}
