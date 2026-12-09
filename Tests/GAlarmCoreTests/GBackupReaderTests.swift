import XCTest
import Foundation
@testable import GAlarmCore

final class GBackupReaderTests: XCTestCase {
    private enum Fault: Error { case injected }
    func testShortReadsAreJoinedUntilEOF() throws {
        let bytes = Data(#"{"version":1,"records":[]}"#.utf8)
        var offset = 0
        let actual = try GBackupReader.read(maxBytes: bytes.count) { count in
            guard offset < bytes.count else { return nil }
            let end = min(offset + min(3, count), bytes.count)
            defer { offset = end }
            return bytes.subdata(in: offset..<end)
        }
        XCTAssertEqual(actual, bytes)
        XCTAssertEqual(try GAlarmBackup.decode(actual).records, [])
    }
    func testExactLimitAndOneByteTooMany() throws {
        var chunks = [Data([1, 2]), Data([3, 4]), Data()]
        XCTAssertEqual(try GBackupReader.read(maxBytes: 4) { _ in chunks.removeFirst() }, Data([1,2,3,4]))
        chunks = [Data([1,2]), Data([3,4]), Data([5])]
        XCTAssertThrowsError(try GBackupReader.read(maxBytes: 4) { _ in chunks.removeFirst() })
        XCTAssertThrowsError(try GBackupReader.read(maxBytes: 2) { _ in Data([1,2,3,4]) })
    }
    func testReadFailureDoesNotReturnPrefix() throws {
        var reads = 0
        XCTAssertThrowsError(try GBackupReader.read(maxBytes: 8) { _ in
            reads += 1
            if reads == 1 { return Data([1]) }
            throw Fault.injected
        })
        XCTAssertEqual(reads, 2)
    }
    func testActualFileRoundTrip() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        let bytes = try GAlarmBackup.forExport(AlarmSnapshot(records: [AlarmRecord(label: String(repeating: "я", count: 100_000))])).encode()
        try bytes.write(to: url)
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        XCTAssertEqual(try GBackupReader.read(from: handle), bytes)
    }
}
