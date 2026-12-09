import XCTest
import Foundation
@testable import GAlarmCore

final class GStressTests: XCTestCase {
    private enum Fault: Error { case injected }
    private func uuid(_ n: Int) -> UUID {
        UUID(uuidString: String(format:"00000000-0000-0000-0000-%012llx",Int64(n)))!
    }
    func testExhaustiveRecoveryObservations() throws {
        let old=AlarmRecord(id:uuid(1),hour:7,enabled:true)
        var replacement=AlarmRecord(id:uuid(2),hour:8,enabled:true)
        replacement.creationID=old.creationKey
        let unknown=uuid(3)
        let pending=try AlarmSnapshot(records:[old]).beginning(AlarmChange(oldID:old.id,replacement:replacement))
        let states:[Set<UUID>]=[[],[old.id],[replacement.id],[old.id,replacement.id]]
        var cases=0
        for first in states {
            for second in states {
                for third in states {
                    for fourth in states {
                        let script=[first,second,third,fourth].map{$0.union([unknown])}
                        var reads=0, cancels=[UUID]()
                        do {
                            let outcome=try JournalRecovery.run(snapshot:pending,requireAuthorization:{},readActiveIDs:{
                                let state=script[min(reads,script.count-1)];reads+=1;return state
                            },cancel:{cancels.append($0)})
                            try outcome.snapshot.validate()
                            XCTAssertNil(outcome.snapshot.pending)
                            XCTAssertTrue(outcome.unknownIDs.contains(unknown))
                            XCTAssertEqual(outcome.snapshot.records.count,1)
                        } catch {
                            XCTAssertTrue(error is JournalError)
                            XCTAssertNotNil(pending.pending)
                        }
                        XCTAssertLessThanOrEqual(cancels.count,1)
                        XCTAssertTrue(cancels.allSatisfy{$0==old.id})
                        XCTAssertLessThanOrEqual(reads,8)
                        cases+=1
                    }
                }
            }
        }
        XCTAssertEqual(cases,256)
        print("G STRESS recovery observation sequences: \(cases)")
    }
    func testInjectedFailuresAtEveryRecoveryBoundary() throws {
        let old=AlarmRecord(id:uuid(1),enabled:true)
        var next=AlarmRecord(id:uuid(2),hour:8,enabled:true);next.creationID=old.creationKey
        let pending=try AlarmSnapshot(records:[old]).beginning(AlarmChange(oldID:old.id,replacement:next))
        // In the stable replacement path there are eleven adapter calls:
        // seven authorization checks, three reads and one cancellation.
        for failAt in 1...11 {
            var step=0,cancels=0
            var active:Set<UUID>=[old.id,next.id]
            func tick() throws { step+=1;if step==failAt {throw Fault.injected} }
            XCTAssertThrowsError(try JournalRecovery.run(snapshot:pending,requireAuthorization:tick,readActiveIDs:{try tick();return active},cancel:{ id in
                cancels+=1;try tick();active.remove(id)
            }))
            XCTAssertEqual(step,failAt)
            XCTAssertLessThanOrEqual(cancels,1)
            XCTAssertNotNil(pending.pending)
            let recovered=try JournalRecovery.run(snapshot:pending,requireAuthorization:{},readActiveIDs:{active},cancel:{active.remove($0)})
            XCTAssertEqual(recovered.snapshot.records,[next])
        }
        print("G STRESS injected adapter failures: 11")
    }
    func testRepeatedSaveAndRefreshFlood() throws {
        var gate=AlarmSyncGate()
        let input=AlarmRecord(id:uuid(10),hour:7,enabled:true)
        var snapshot=AlarmSnapshot()
        for i in 0..<1000 {
            XCTAssertTrue(gate.beginMutation())
            for _ in 0..<20 { XCTAssertFalse(gate.requestRefresh()) }
            XCTAssertFalse(gate.beginMutation())
            let mutation=try AlarmMutation.prepare(input:input,existing:false,snapshot:snapshot)
            if i==0 {
                let pending=try snapshot.beginning(AlarmChange(oldID:nil,replacement:mutation.candidate))
                snapshot=try pending.recovery(activeIDs:[mutation.candidate.id]).result
            } else { XCTAssertTrue(mutation.unchanged) }
            XCTAssertTrue(gate.finishMutation(allowDeferredRefresh:true))
            XCTAssertEqual(snapshot.records.count,1)
            XCTAssertEqual(snapshot.records[0].creationKey,input.creationKey)
        }
        XCTAssertFalse(gate.needsRefresh)
        print("G STRESS repeated saves: 1000; coalesced notifications: 20000")
    }
    func testIdentityCollisionsRejectedBeforeMutation() throws {
        let a=AlarmRecord(id:uuid(1),creationID:uuid(2))
        let b=AlarmRecord(id:uuid(2),creationID:uuid(3))
        XCTAssertThrowsError(try AlarmSnapshot(records:[a,b]).validate())
        var edited=a;edited.hour=8
        XCTAssertThrowsError(try AlarmMutation.prepare(input:edited,existing:true,snapshot:AlarmSnapshot(records:[a]),newID:{a.creationKey}))
        XCTAssertThrowsError(try AlarmSnapshot(records:[a]).beginning(AlarmChange(oldID:a.id,replacement:AlarmRecord(id:a.creationKey))))
    }
    func testOversizedAndCorruptArchiveRemainUntouched() throws {
        let dir=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)
        defer {try? FileManager.default.removeItem(at:dir)}
        let url=dir.appendingPathComponent("alarms.json")
        let data=Data(repeating:65,count:JournalDisk.maxBytes+1)
        try data.write(to:url)
        XCTAssertThrowsError(try JournalDisk.loadIfPresent(from:url))
        XCTAssertThrowsError(try JournalDisk.save(AlarmSnapshot(),replacing:nil,to:url))
        XCTAssertEqual(try Data(contentsOf:url),data)
        let corrupt=Data("{".utf8);try corrupt.write(to:url)
        XCTAssertThrowsError(try JournalDisk.save(AlarmSnapshot(),replacing:nil,to:url))
        XCTAssertEqual(try Data(contentsOf:url),corrupt)
    }
}
