import XCTest
@testable import GAlarmCore
final class AlarmToneTests: XCTestCase {
    func testPCMFormatAndDistinctSounds() {
        let waves = AlarmTone.allCases.map { $0.wave() }
        for (tone, data) in zip(AlarmTone.allCases, waves) {
            let expected: [AlarmTone:Int] = [.dawn:4,.pulse:4,.chime:4,.gentle:20,.horizon:12,.breeze:8]
            XCTAssertEqual(tone.duration, expected[tone])
            XCTAssertEqual(data.count, 44 + 22050 * tone.duration * 2)
            XCTAssertEqual(String(decoding: data.prefix(4), as: UTF8.self), "RIFF")
            XCTAssertEqual(String(decoding: data[8..<12], as: UTF8.self), "WAVE")
            XCTAssertEqual(String(decoding: data[36..<40], as: UTF8.self), "data")
            XCTAssertTrue(data.dropFirst(44).contains { $0 != 0 })
        }
        XCTAssertEqual(Set(waves).count, 6)
    }
    func testGentleRamp() {
        let data = AlarmTone.gentle.wave()
        func peak(_ seconds: Range<Int>) -> Int {
            var maxValue = 0
            for index in (seconds.lowerBound * 22050)..<(seconds.upperBound * 22050) {
                let offset = 44 + index * 2
                let sample = Int16(bitPattern: UInt16(data[offset]) | UInt16(data[offset + 1]) << 8)
                maxValue = max(maxValue, abs(Int(sample)))
            }
            return maxValue
        }
        XCTAssertGreaterThan(peak(16..<20), peak(0..<4) * 2)
        XCTAssertLessThan(peak(16..<20), 32767)
    }
    func testLegacyAndNewArchive() throws {
        var record = AlarmRecord()
        XCTAssertNil(record.tone)
        record.tone = .dawn
        XCTAssertEqual(try AlarmArchive.decode(AlarmArchive.encode([record])), [record])
    }
    func testToneChangeIsNotNoOp() throws {
        let old = AlarmRecord(enabled: true)
        var new = old; new.tone = .pulse
        let result = try AlarmMutation.prepare(input: new, existing: true, snapshot: AlarmSnapshot(records: [old]))
        XCTAssertFalse(result.unchanged)
        XCTAssertEqual(result.candidate.tone, .pulse)
    }
}
