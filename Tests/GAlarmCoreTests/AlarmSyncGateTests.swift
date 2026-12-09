import XCTest
@testable import GAlarmCore

final class AlarmSyncGateTests: XCTestCase {
    func testIdleRefreshRunsImmediately() {
        var gate = AlarmSyncGate()
        XCTAssertTrue(gate.requestRefresh())
        XCTAssertFalse(gate.needsRefresh)
    }
    func testMutationCoalescesBurstIntoSingleDeferredRefresh() {
        var gate = AlarmSyncGate()
        XCTAssertTrue(gate.beginMutation())
        for _ in 0..<1000 { XCTAssertFalse(gate.requestRefresh()) }
        XCTAssertTrue(gate.needsRefresh)
        XCTAssertTrue(gate.finishMutation(allowDeferredRefresh: true))
        XCTAssertFalse(gate.needsRefresh)
        XCTAssertFalse(gate.mutating)
        XCTAssertFalse(gate.finishMutation(allowDeferredRefresh: true))
    }
    func testNoNotificationMeansNoExtraRefresh() {
        var gate = AlarmSyncGate()
        XCTAssertTrue(gate.beginMutation())
        XCTAssertFalse(gate.finishMutation(allowDeferredRefresh: true))
        XCTAssertFalse(gate.needsRefresh)
    }
    func testConcurrentMutationRejectedWithoutLosingNotification() {
        var gate = AlarmSyncGate()
        XCTAssertTrue(gate.beginMutation())
        XCTAssertFalse(gate.requestRefresh())
        XCTAssertFalse(gate.beginMutation())
        XCTAssertTrue(gate.finishMutation(allowDeferredRefresh: true))
        XCTAssertTrue(gate.beginMutation())
        XCTAssertFalse(gate.finishMutation(allowDeferredRefresh: true))
    }
    func testUnconfirmedJournalDoesNotRetryImmediately() {
        var gate = AlarmSyncGate()
        XCTAssertTrue(gate.beginMutation())
        XCTAssertFalse(gate.requestRefresh())
        XCTAssertFalse(gate.finishMutation(allowDeferredRefresh: false))
        XCTAssertTrue(gate.needsRefresh)
        XCTAssertFalse(gate.mutating)
        XCTAssertTrue(gate.requestRefresh())
        XCTAssertFalse(gate.needsRefresh)
    }
    func testPendingRefreshSurvivesAnotherBlockedMutation() {
        var gate = AlarmSyncGate()
        XCTAssertTrue(gate.beginMutation())
        XCTAssertFalse(gate.requestRefresh())
        XCTAssertFalse(gate.finishMutation(allowDeferredRefresh: false))
        XCTAssertTrue(gate.beginMutation())
        XCTAssertTrue(gate.finishMutation(allowDeferredRefresh: true))
        XCTAssertFalse(gate.needsRefresh)
    }
    func testRepeatedMutationsHaveIndependentNotificationState() {
        var gate = AlarmSyncGate()
        for _ in 0..<100 {
            XCTAssertTrue(gate.beginMutation())
            XCTAssertFalse(gate.requestRefresh())
            XCTAssertTrue(gate.finishMutation(allowDeferredRefresh: true))
            XCTAssertTrue(gate.requestRefresh())
        }
        XCTAssertFalse(gate.mutating)
        XCTAssertFalse(gate.needsRefresh)
    }
}
