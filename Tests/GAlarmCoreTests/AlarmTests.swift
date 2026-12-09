import XCTest
import Foundation
@testable import GAlarmCore
final class AlarmTests: XCTestCase {
    private var utc: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(secondsFromGMT: 0)!; return c }
    private func date(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date { utc.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))! }
    func testSameDay() { XCTAssertEqual(AlarmRecord().nextOccurrence(after: date(7, 6), calendar: utc), date(7, 7)) }
    func testTomorrow() { XCTAssertEqual(AlarmRecord().nextOccurrence(after: date(7, 8), calendar: utc), date(8, 7)) }
    func testStrictlyFuture() { XCTAssertEqual(AlarmRecord().nextOccurrence(after: date(7, 7), calendar: utc), date(8, 7)) }
    func testWeekly() { XCTAssertEqual(AlarmRecord(days: [.wednesday,.friday]).nextOccurrence(after: date(7, 8), calendar: utc), date(9, 7)) }
    func testNextWeek() { XCTAssertEqual(AlarmRecord(days: [.monday]).nextOccurrence(after: date(7, 8), calendar: utc), date(14, 7)) }
    func testInvalidTime() { XCTAssertNil(AlarmRecord(hour: 24).nextOccurrence(after: date(7, 8), calendar: utc)) }
    func testInvalidLabel() { XCTAssertFalse(AlarmRecord(label: "  ").valid) }
    func testArchiveRoundTrip() throws { let a = [AlarmRecord(days: [.monday,.friday], enabled: true)]; XCTAssertEqual(try AlarmArchive.decode(AlarmArchive.encode(a)), a) }
    func testCorruptArchive() { XCTAssertThrowsError(try AlarmArchive.decode(Data("bad".utf8))) }
    func testFormatting() { XCTAssertEqual(AlarmRecord(hour: 6, minute: 5, days: [.friday,.monday]).clockText, "06:05"); XCTAssertEqual(AlarmRecord(days: [.friday,.monday]).repeatText, "Пн · Пт") }
}
