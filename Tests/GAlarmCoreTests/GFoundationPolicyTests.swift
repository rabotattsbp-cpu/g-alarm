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
}
