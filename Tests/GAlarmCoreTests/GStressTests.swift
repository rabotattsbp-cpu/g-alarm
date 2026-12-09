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
    func testBackupChunkBoundariesAndRepeatedImport() throws {
        let original = (0..<300).map { _ in AlarmRecord(label: String(repeating: "я", count: 300), enabled: true) }
        let backup = try GAlarmBackup.forExport(AlarmSnapshot(records: original))
        let bytes = try backup.encode()
        for chunkSize in [1, 7, 63, 1024, 65536] {
            var offset = 0
            let read = try GBackupReader.read(maxBytes: bytes.count) { count in
                guard offset < bytes.count else { return nil }
                let end = min(bytes.count, offset + min(count, chunkSize))
                defer { offset = end }
                return bytes.subdata(in: offset..<end)
            }
            XCTAssertEqual(read, bytes)
            let restored = try GAlarmBackup.decode(read).additions(to: AlarmSnapshot())
            XCTAssertEqual(restored.count, original.count)
            XCTAssertTrue(restored.allSatisfy { !$0.enabled })
            XCTAssertEqual(try backup.additions(to: AlarmSnapshot(records: restored)), [])
        }
        print("G STRESS backup: 300 records, 5 read boundaries, repeated import remains idempotent")
    }
    func testIdentityCollisionsRejectedBeforeMutation() throws {
        let a=AlarmRecord(id:uuid(1),creationID:uuid(2))
        let b=AlarmRecord(id:uuid(2),creationID:uuid(3))
        XCTAssertThrowsError(try AlarmSnapshot(records:[a,b]).validate())
        var edited=a;edited.hour=8
        XCTAssertThrowsError(try AlarmMutation.prepare(input:edited,existing:true,snapshot:AlarmSnapshot(records:[a]),newID:{a.creationKey}))
        XCTAssertThrowsError(try AlarmSnapshot(records:[a]).beginning(AlarmChange(oldID:a.id,replacement:AlarmRecord(id:a.creationKey))))
    }
    private final class WriterResults: @unchecked Sendable {
        private let lock = NSLock()
        private var successes: [Int] = []
        private var rejections = 0
        private var unexpected: [String] = []
        func record(_ index: Int, error: Error?) {
            lock.lock(); defer { lock.unlock() }
            if let error {
                let reason = error as? JournalError
                if reason == .archiveBusy || reason == .archiveChanged { rejections += 1 }
                else { unexpected.append(String(describing: error)) }
            } else { successes.append(index) }
        }
        func snapshot() -> ([Int], Int, [String]) {
            lock.lock(); defer { lock.unlock() }
            return (successes, rejections, unexpected)
        }
    }
    func testConcurrentGuardedWritersCannotLoseUpdates() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let base = AlarmSnapshot(records: [AlarmRecord(hour: 6)])
        let candidates = (0..<32).map { _ in AlarmSnapshot(records: [AlarmRecord(hour: 8)]) }
        for round in 0..<8 {
            let url = root.appendingPathComponent(String(round)).appendingPathComponent("alarms.json")
            let expected: AlarmSnapshot? = round.isMultiple(of: 2) ? nil : base
            if let expected { try JournalDisk.save(expected, replacing: nil, to: url) }
            let results = WriterResults()
            DispatchQueue.concurrentPerform(iterations: candidates.count) { i in
                do {
                    try JournalDisk.save(candidates[i], replacing: expected, to: url)
                    results.record(i, error: nil)
                } catch { results.record(i, error: error) }
            }
            let (winners, rejected, unexpected) = results.snapshot()
            XCTAssertTrue(unexpected.isEmpty, unexpected.joined(separator: "; "))
            XCTAssertEqual(winners.count, 1)
            XCTAssertEqual(rejected, candidates.count - 1)
            if let winner = winners.first {
                XCTAssertEqual(try JournalDisk.load(from: url), candidates[winner])
            }
        }
        print("G STRESS concurrent guarded writes: 256 attempts; exactly one winner per round")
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
        for _ in 0..<32 {
            XCTAssertThrowsError(try JournalDisk.save(AlarmSnapshot(),to:url))
            XCTAssertEqual(try Data(contentsOf:url),corrupt)
        }
        print("G STRESS direct-write rejection against corrupt archive: 32 attempts")
    }

    func testEveryTruncatedBackupRejectedWithoutImport() throws {
        let original = AlarmRecord(label: "Synthetic fixture", enabled: true)
        let backup = try GAlarmBackup(records: [original])
        let compact = try JSONEncoder().encode(backup)
        for end in 0..<compact.count {
            XCTAssertThrowsError(try GAlarmBackup.decode(Data(compact.prefix(end))), "truncated at \(end)")
        }
        XCTAssertEqual(try GAlarmBackup.decode(compact), backup)
        print("G STRESS backup truncations: \(compact.count)")
    }

    #if canImport(CryptoKit)
    func testEveryCiphertextByteTamperRejected() throws {
        let backup = try GAlarmBackup(records: [AlarmRecord(label: "Synthetic fixture")])
        let key = GBackupCrypto.newKey()
        let sealed = try GProtectedBackup.decode(GBackupCrypto.seal(backup, keyText: key)).sealed
        for offset in sealed.indices {
            var damaged = sealed
            damaged[offset] ^= 1
            let bytes = try GProtectedBackup(sealed: damaged).encode()
            XCTAssertThrowsError(try GBackupCrypto.open(bytes, keyText: key))
        }
        print("G STRESS authenticated envelope tamper cases: \(sealed.count)")
    }
    #endif

    func testCombinedGuardianPerformanceAndBackupRecovery() throws {
        let originals = (0..<300).map { _ in AlarmRecord(label: "Synthetic fixture", enabled: true) }
        let backup = try GAlarmBackup.forExport(AlarmSnapshot(records: originals))
        let restored = try GAlarmBackup.decode(backup.encode()).additions(to: AlarmSnapshot())
        let snapshot = AlarmSnapshot(records: restored)
        try snapshot.validate()
        let unknown = UUID()
        var history = GGuardian.History()
        var budget = GPerformance.RequestBudget()
        for i in 0..<512 {
            let busy = i.isMultiple(of: 2), ringing = i.isMultiple(of: 3)
            let permitted = GPerformance.allowsOptionalRequest(foreground: true, busy: busy, criticalActivity: ringing, archiveBlocked: false)
            let accepted = budget.begin(at: Double(i), automaticInterval: 300, manual: true, allowed: permitted)
            if busy || ringing { XCTAssertFalse(accepted) }
            let ids: Set<UUID> = [unknown]
            let report = AlarmDiagnostics.inspect(snapshot: snapshot, archiveOK: true, busy: busy, authorized: true, first: ids, second: ids, activitiesEnabled: true)
            XCTAssertFalse(report.consistent)
            history.record(report.state)
            let outcome = try JournalRecovery.run(snapshot: snapshot, requireAuthorization: {}, readActiveIDs: { ids }, cancel: { _ in XCTFail("Unknown alarm must not be cancelled") })
            XCTAssertEqual(outcome.snapshot, snapshot)
            XCTAssertEqual(outcome.unknownIDs, ids)
            XCTAssertLessThanOrEqual(history.issues.count, GGuardian.History.capacity)
        }
        XCTAssertTrue(restored.allSatisfy { !$0.enabled })
        XCTAssertEqual(try backup.additions(to: snapshot), [])
        print("G STRESS integrated policy and restore observations: 512")
    }
}
