import XCTest
import Foundation
@testable import GAlarmCore

final class ArchiveIntegrityTests: XCTestCase {
    private func withArchive(_ body: (URL) throws -> Void) throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try body(folder.appendingPathComponent("alarms.json"))
    }
    func testMissingFileIsRecognized() throws {
        try withArchive { url in
            XCTAssertNil(try JournalDisk.loadIfPresent(from: url))
            try JournalDisk.verify(expected: nil, at: url)
        }
    }
    func testFirstGuardedWrite() throws {
        try withArchive { url in
            let snapshot = AlarmSnapshot(records: [AlarmRecord()])
            try JournalDisk.save(snapshot, replacing: nil, to: url)
            XCTAssertEqual(try JournalDisk.loadIfPresent(from: url), snapshot)
        }
    }
    func testGuardedPendingAndConfirmedWrites() throws {
        try withArchive { url in
            let old = AlarmRecord(enabled: true)
            let new = AlarmRecord(hour: 8, enabled: true)
            let initial = AlarmSnapshot(records: [old])
            try JournalDisk.save(initial, replacing: nil, to: url)
            let pending = try initial.beginning(AlarmChange(oldID: old.id, replacement: new))
            try JournalDisk.save(pending, replacing: initial, to: url)
            let result = try pending.recovery(activeIDs: [new.id]).result
            try JournalDisk.save(result, replacing: pending, to: url)
            XCTAssertEqual(try JournalDisk.load(from: url), result)
        }
    }
    func testUnexpectedArchiveCannotBeOverwritten() throws {
        try withArchive { url in
            let external = AlarmSnapshot(records: [AlarmRecord()])
            try JournalDisk.save(external, to: url)
            let bytes = try Data(contentsOf: url)
            XCTAssertThrowsError(try JournalDisk.save(AlarmSnapshot(), replacing: nil, to: url)) {
                XCTAssertEqual($0 as? JournalError, .archiveChanged)
            }
            XCTAssertEqual(try Data(contentsOf: url), bytes)
        }
    }
    func testStaleSnapshotCannotErasePendingChange() throws {
        try withArchive { url in
            let old = AlarmRecord(enabled: true)
            let initial = AlarmSnapshot(records: [old])
            try JournalDisk.save(initial, to: url)
            let pending = try initial.beginning(AlarmChange(oldID: old.id, replacement: nil))
            try JournalDisk.save(pending, replacing: initial, to: url)
            XCTAssertThrowsError(try JournalDisk.save(AlarmSnapshot(), replacing: initial, to: url))
            XCTAssertEqual(try JournalDisk.load(from: url), pending)
        }
    }
    func testCorruptionIsNotMissingAndBytesArePreserved() throws {
        try withArchive { url in
            let data = Data("corrupt".utf8)
            try data.write(to: url)
            XCTAssertThrowsError(try JournalDisk.loadIfPresent(from: url))
            XCTAssertThrowsError(try JournalDisk.save(AlarmSnapshot(), replacing: nil, to: url))
            XCTAssertEqual(try Data(contentsOf: url), data)
        }
    }
    func testDisappearedArchiveIsNotRecreatedFromMemory() throws {
        try withArchive { url in
            let initial = AlarmSnapshot(records: [AlarmRecord()])
            try JournalDisk.save(initial, to: url)
            try FileManager.default.removeItem(at: url)
            XCTAssertThrowsError(try JournalDisk.save(initial, replacing: initial, to: url))
            XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
        }
    }
    func testInvalidCandidateNeverOverwritesValidArchive() throws {
        try withArchive { url in
            let old = AlarmRecord()
            let initial = AlarmSnapshot(records: [old])
            try JournalDisk.save(initial, to: url)
            XCTAssertThrowsError(try JournalDisk.save(AlarmSnapshot(records: [old,old]), replacing: initial, to: url))
            XCTAssertEqual(try JournalDisk.load(from: url), initial)
        }
    }
    func testDirectoryAtArchivePathIsNotMissing() throws {
        try withArchive { url in
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false)
            XCTAssertThrowsError(try JournalDisk.loadIfPresent(from: url))
            XCTAssertThrowsError(try JournalDisk.save(AlarmSnapshot(), replacing: nil, to: url))
            var isDirectory: ObjCBool = false
            XCTAssertTrue(FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory))
            XCTAssertTrue(isDirectory.boolValue)
        }
    }
    func testCorruptArchiveStopsBeforeSystemMutation() throws {
        try withArchive { url in
            let snapshot = AlarmSnapshot(records: [AlarmRecord(enabled: true)])
            try JournalDisk.save(snapshot, to: url)
            try Data("broken".utf8).write(to: url)
            var called = false
            XCTAssertThrowsError(try {
                try JournalDisk.verify(expected: snapshot, at: url)
                called = true
            }())
            XCTAssertFalse(called)
        }
    }
}
