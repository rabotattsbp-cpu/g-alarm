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
    func testMissingFileCodesAcrossFoundationPlatforms() {
        let missing = NSError(domain: NSPOSIXErrorDomain, code: Int(POSIXErrorCode.ENOENT.rawValue))
        for code in [CocoaError.Code.fileNoSuchFile, .fileReadNoSuchFile] {
            XCTAssertTrue(JournalDisk.isMissingFile(NSError(domain: NSCocoaErrorDomain, code: code.rawValue)))
            XCTAssertTrue(JournalDisk.isMissingFile(NSError(domain: NSCocoaErrorDomain, code: code.rawValue,
                                                            userInfo: [NSUnderlyingErrorKey: missing])))
        }
    }
    func testNonMissingErrorsNeverPermitArchiveInitialization() {
        for code in [POSIXErrorCode.EACCES, .ENOTDIR, .EIO] {
            let cause = NSError(domain: NSPOSIXErrorDomain, code: Int(code.rawValue))
            for cocoa in [CocoaError.Code.fileNoSuchFile, .fileReadNoSuchFile] {
                XCTAssertFalse(JournalDisk.isMissingFile(NSError(domain: NSCocoaErrorDomain, code: cocoa.rawValue,
                                                                userInfo: [NSUnderlyingErrorKey: cause])))
            }
        }
        XCTAssertFalse(JournalDisk.isMissingFile(NSError(domain: NSCocoaErrorDomain,
                                                        code: CocoaError.Code.fileReadNoPermission.rawValue)))
        XCTAssertFalse(JournalDisk.isMissingFile(NSError(domain: "unrelated", code: CocoaError.Code.fileNoSuchFile.rawValue)))
    }
    func testExistingArchiveMissingReturnsExactArchiveChangedError() throws {
        try withArchive { url in
            XCTAssertThrowsError(try JournalDisk.loadIfPresent(from: url, requiringExisting: true)) {
                XCTAssertEqual($0 as? JournalError, .archiveChanged)
            }
            XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
        }
    }
    func testSymlinkToValidArchiveCannotBeReadOrReplaced() throws {
        try withArchive { url in
            let target = url.deletingLastPathComponent().appendingPathComponent("real.json")
            let snapshot = AlarmSnapshot(records: [AlarmRecord()])
            try JournalDisk.save(snapshot, to: target)
            let bytes = try Data(contentsOf: target)
            try FileManager.default.createSymbolicLink(at: url, withDestinationURL: target)
            XCTAssertThrowsError(try JournalDisk.load(from: url))
            XCTAssertThrowsError(try JournalDisk.loadIfPresent(from: url))
            XCTAssertThrowsError(try JournalDisk.save(AlarmSnapshot(), replacing: nil, to: url))
            XCTAssertThrowsError(try JournalDisk.save(AlarmSnapshot(), to: url))
            XCTAssertEqual(try Data(contentsOf: target), bytes)
            XCTAssertEqual(try FileManager.default.destinationOfSymbolicLink(atPath: url.path), target.path)
        }
    }
    func testDanglingSymlinkIsNotMissing() throws {
        try withArchive { url in
            let target = url.deletingLastPathComponent().appendingPathComponent("missing.json")
            try FileManager.default.createSymbolicLink(at: url, withDestinationURL: target)
            XCTAssertThrowsError(try JournalDisk.loadIfPresent(from: url))
            XCTAssertThrowsError(try JournalDisk.save(AlarmSnapshot(), replacing: nil, to: url))
            XCTAssertThrowsError(try JournalDisk.save(AlarmSnapshot(), to: url))
            XCTAssertEqual(try FileManager.default.destinationOfSymbolicLink(atPath: url.path), target.path)
            XCTAssertFalse(FileManager.default.fileExists(atPath: target.path))
        }
    }
    func testParentRegularFileIsNotMissingArchive() throws {
        try withArchive { url in
            let bytes = Data("parent".utf8)
            try bytes.write(to: url)
            let child = url.appendingPathComponent("alarms.json")
            XCTAssertThrowsError(try JournalDisk.loadIfPresent(from: child))
            XCTAssertThrowsError(try JournalDisk.save(AlarmSnapshot(), replacing: nil, to: child))
            XCTAssertEqual(try Data(contentsOf: url), bytes)
        }
    }
    func testOversizedArchiveIsNotMissingOrOverwritten() throws {
        try withArchive { url in
            let bytes = Data(repeating: 65, count: JournalDisk.maxBytes + 1)
            try bytes.write(to: url)
            XCTAssertThrowsError(try JournalDisk.loadIfPresent(from: url))
            XCTAssertThrowsError(try JournalDisk.save(AlarmSnapshot(), replacing: nil, to: url))
            XCTAssertThrowsError(try JournalDisk.save(AlarmSnapshot(), to: url))
            XCTAssertEqual(try Data(contentsOf: url), bytes)
        }
    }
    func testEmptyArchiveIsNotMissingOrOverwritten() throws {
        try withArchive { url in
            try Data().write(to: url)
            XCTAssertThrowsError(try JournalDisk.loadIfPresent(from: url))
            XCTAssertThrowsError(try JournalDisk.save(AlarmSnapshot(), replacing: nil, to: url))
            XCTAssertEqual(try Data(contentsOf: url), Data())
        }
    }
    func testBusyWriterRejectsBothWriteOverloadsAndReleasesLock() throws {
        try withArchive { url in
            let initial = AlarmSnapshot(records: [AlarmRecord()])
            let candidate = AlarmSnapshot(records: [AlarmRecord(hour: 8)])
            try JournalDisk.save(initial, replacing: nil, to: url)
            let bytes = try Data(contentsOf: url)
            try JournalDisk.withExclusiveArchiveLock(at: url) {
                XCTAssertThrowsError(try JournalDisk.save(candidate, replacing: initial, to: url)) {
                    XCTAssertEqual($0 as? JournalError, .archiveBusy)
                }
                XCTAssertThrowsError(try JournalDisk.save(candidate, to: url)) {
                    XCTAssertEqual($0 as? JournalError, .archiveBusy)
                }
                XCTAssertEqual(try Data(contentsOf: url), bytes)
            }
            try JournalDisk.save(candidate, replacing: initial, to: url)
            XCTAssertEqual(try JournalDisk.load(from: url), candidate)
        }
    }
    func testLockReleasedAfterThrowWithoutChangingArchive() throws {
        try withArchive { url in
            let initial = AlarmSnapshot(records: [AlarmRecord()])
            try JournalDisk.save(initial, replacing: nil, to: url)
            XCTAssertThrowsError(try JournalDisk.withExclusiveArchiveLock(at: url) {
                throw JournalError.invalidChange
            })
            XCTAssertEqual(try JournalDisk.load(from: url), initial)
            try JournalDisk.save(initial, replacing: initial, to: url)
        }
    }
    func testLockSymlinkDoesNotTouchTargetOrArchive() throws {
        try withArchive { url in
            let lock = url.appendingPathExtension("lock")
            let target = url.deletingLastPathComponent().appendingPathComponent("target")
            let bytes = Data("preserve".utf8)
            try bytes.write(to: target)
            try FileManager.default.createSymbolicLink(at: lock, withDestinationURL: target)
            XCTAssertThrowsError(try JournalDisk.save(AlarmSnapshot(), replacing: nil, to: url))
            XCTAssertEqual(try Data(contentsOf: target), bytes)
            XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
        }
    }
    func testInvalidLockFileNeverAllowsOverwrite() throws {
        try withArchive { url in
            let initial = AlarmSnapshot(records: [AlarmRecord()])
            try JournalDisk.save(initial, replacing: nil, to: url)
            let lock = url.appendingPathExtension("lock")
            let bytes = try Data(contentsOf: url)
            let bad = Data("not a lock".utf8)
            try bad.write(to: lock)
            XCTAssertThrowsError(try JournalDisk.save(AlarmSnapshot(), replacing: initial, to: url))
            XCTAssertEqual(try Data(contentsOf: url), bytes)
            XCTAssertEqual(try Data(contentsOf: lock), bad)
        }
    }
    func testDirectWriteCannotOverwriteCorruptOrEmptyArchive() throws {
        try withArchive { url in
            for bytes in [Data(), Data("{".utf8), Data("{\"records\":[] ,\"pending\":false}".utf8)] {
                try bytes.write(to: url)
                XCTAssertThrowsError(try JournalDisk.save(AlarmSnapshot(records: [AlarmRecord()]), to: url))
                XCTAssertEqual(try Data(contentsOf: url), bytes)
            }
        }
    }
    func testDirectWriteStillAcceptsValidArchiveAndFirstCreation() throws {
        try withArchive { url in
            let first = AlarmSnapshot(records: [AlarmRecord(hour: 6)])
            let second = AlarmSnapshot(records: [AlarmRecord(hour: 8)])
            try JournalDisk.save(first, to: url)
            XCTAssertEqual(try JournalDisk.load(from: url), first)
            try JournalDisk.save(second, to: url)
            XCTAssertEqual(try JournalDisk.load(from: url), second)
        }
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
