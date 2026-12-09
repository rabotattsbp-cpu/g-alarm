import Foundation
import XCTest
@testable import GAlarmCore

final class RecoveryRunnerTests: XCTestCase {
    private enum Simulated: Error { case denied, read, cancel, unexpectedRead }
    private let old = AlarmRecord(hour: 7, enabled: true)
    private let next = AlarmRecord(hour: 8, enabled: true)
    private func pending() throws -> AlarmSnapshot {
        try AlarmSnapshot(records: [old]).beginning(AlarmChange(oldID: old.id, replacement: next))
    }
    private final class Fake {
        var reads: [Set<UUID>]
        var events: [String] = []
        var cancelled: [UUID] = []
        var failAuthorizationAt: Int?
        var failReadAt: Int?
        var failCancel = false
        var authCount = 0
        var readCount = 0
        init(_ reads: [Set<UUID>]) { self.reads = reads }
        func auth() throws {
            authCount += 1
            if authCount == failAuthorizationAt { throw Simulated.denied }
        }
        func read() throws -> Set<UUID> {
            readCount += 1
            events.append("read")
            if readCount == failReadAt { throw Simulated.read }
            guard !reads.isEmpty else { throw Simulated.unexpectedRead }
            return reads.removeFirst()
        }
        func cancel(_ id: UUID) throws {
            events.append("cancel")
            cancelled.append(id)
            if failCancel { throw Simulated.cancel }
        }
        func run(_ snapshot: AlarmSnapshot) throws -> JournalRecovery.Outcome {
            try JournalRecovery.run(snapshot: snapshot, requireAuthorization: auth, readActiveIDs: read, cancel: cancel)
        }
    }
    func testReplacementConfirmedInOrder() throws {
        let f = Fake([[old.id,next.id],[old.id,next.id],[next.id]])
        let outcome = try f.run(pending())
        XCTAssertEqual(outcome.snapshot.records, [next])
        XCTAssertNil(outcome.snapshot.pending)
        XCTAssertEqual(f.events, ["read","read","cancel","read"])
        XCTAssertEqual(f.cancelled, [old.id])
    }
    func testReplacementDisappearsBeforeCancel() throws {
        let f = Fake([[old.id,next.id],[old.id],[old.id]])
        XCTAssertEqual(try f.run(pending()).snapshot.records, [old])
        XCTAssertTrue(f.cancelled.isEmpty)
    }
    func testLateReplacementRecoveredWithinSameInvocation() throws {
        let f = Fake([[old.id],[old.id,next.id],[old.id,next.id],[old.id,next.id],[next.id]])
        XCTAssertEqual(try f.run(pending()).snapshot.records, [next])
        XCTAssertEqual(f.cancelled, [old.id])
        XCTAssertEqual(f.readCount, 5)
    }
    func testUnstableReadsStopAfterBoundedAttempts() throws {
        let creating = try AlarmSnapshot().beginning(AlarmChange(oldID: nil, replacement: next))
        let f = Fake([[],[next.id],[],[next.id],[],[next.id]])
        XCTAssertThrowsError(try f.run(creating)) { XCTAssertEqual($0 as? JournalError, .systemStateChanged) }
        XCTAssertEqual(f.readCount, 6)
        XCTAssertTrue(f.cancelled.isEmpty)
        XCTAssertNotNil(creating.pending)
    }
    func testCancellationErrorDoesNotRetry() throws {
        let f = Fake([[old.id,next.id],[old.id,next.id]])
        f.failCancel = true
        XCTAssertThrowsError(try f.run(pending())) { XCTAssertEqual($0 as? Simulated, .cancel) }
        XCTAssertEqual(f.cancelled, [old.id])
        XCTAssertEqual(f.readCount, 2)
    }
    func testUnconfirmedCancellationDoesNotRetry() throws {
        let f = Fake([[old.id,next.id],[old.id,next.id],[old.id,next.id]])
        XCTAssertThrowsError(try f.run(pending())) { XCTAssertEqual($0 as? JournalError, .cancellationUnconfirmed) }
        XCTAssertEqual(f.cancelled, [old.id])
    }
    func testAuthorizationRevokedBeforeCancel() throws {
        let f = Fake([[old.id,next.id],[old.id,next.id]])
        f.failAuthorizationAt = 5
        XCTAssertThrowsError(try f.run(pending())) { XCTAssertEqual($0 as? Simulated, .denied) }
        XCTAssertTrue(f.cancelled.isEmpty)
    }
    func testAuthorizationRevokedAfterCancel() throws {
        let f = Fake([[old.id,next.id],[old.id,next.id],[next.id]])
        f.failAuthorizationAt = 7
        XCTAssertThrowsError(try f.run(pending())) { XCTAssertEqual($0 as? Simulated, .denied) }
        XCTAssertEqual(f.cancelled, [old.id])
    }
    func testReadFailureStopsWithoutCancellation() throws {
        let f = Fake([[old.id,next.id]])
        f.failReadAt = 2
        XCTAssertThrowsError(try f.run(pending())) { XCTAssertEqual($0 as? Simulated, .read) }
        XCTAssertTrue(f.cancelled.isEmpty)
    }
    func testUnknownAlarmsAreNeverCancelled() throws {
        let foreign = UUID()
        let f = Fake([[old.id,next.id,foreign],[old.id,next.id,foreign],[next.id,foreign]])
        XCTAssertEqual(try f.run(pending()).unknownIDs, [foreign])
        XCTAssertEqual(f.cancelled, [old.id])
    }
    func testInvalidJournalNeverTouchesSystem() throws {
        let f = Fake([])
        XCTAssertThrowsError(try f.run(AlarmSnapshot(records: [old,old])))
        XCTAssertEqual(f.authCount, 0)
        XCTAssertTrue(f.events.isEmpty)
    }
}
