import Foundation
import XCTest
@testable import GAlarmCore
final class CommandTests: XCTestCase {
    private var cal: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(secondsFromGMT: 0)!; return c }
    private func date(_ h: Int) -> Date { cal.date(from: DateComponents(year: 2026, month: 12, day: 7, hour: h))! }
    func testSimple() throws { XCTAssertEqual(try AlarmCommand.parse("Джи, поставь будильник на 07:30!"), .init(hour: 7, minute: 30)) }
    func testHourOnly() throws { XCTAssertEqual(try AlarmCommand.parse("разбуди меня в 7"), .init(hour: 7)) }
    func testWeekdays() throws { XCTAssertEqual(try AlarmCommand.parse("будильник на 06:45 по будням").draft(now: date(9), calendar: cal).days, [.monday,.tuesday,.wednesday,.thursday,.friday]) }
    func testWeekend() throws { XCTAssertEqual(try AlarmCommand.parse("будильник на 9 по выходным").draft(now: date(9), calendar: cal).days, [.saturday,.sunday]) }
    func testDaily() throws { XCTAssertEqual(try AlarmCommand.parse("будильник на 8 каждый день").draft(now: date(9), calendar: cal).days.count, 7) }
    func testTomorrowAfterTime() throws { let r = try AlarmCommand.parse("разбуди меня завтра в 7").draft(now: date(9), calendar: cal); XCTAssertEqual(cal.component(.day, from: r.nextOccurrence(after: date(9), calendar: cal)!), 8) }
    func testTomorrowBeforeTimeRejected() { XCTAssertThrowsError(try AlarmCommand.parse("разбуди меня завтра в 7").draft(now: date(6), calendar: cal)) }
    func testTomorrowSuffix() throws { XCTAssertEqual(try AlarmCommand.parse("будильник на 7 завтра").repeatMode, .tomorrow) }
    func testInvalidHour() { XCTAssertThrowsError(try AlarmCommand.parse("будильник на 24:00")) }
    func testInvalidMinute() { XCTAssertThrowsError(try AlarmCommand.parse("будильник на 7:60")) }
    func testNegativeCommand() { XCTAssertThrowsError(try AlarmCommand.parse("не ставь будильник на 7")) }
    func testAmbiguity() { XCTAssertThrowsError(try AlarmCommand.parse("будильник на 7 или 8")); XCTAssertThrowsError(try AlarmCommand.parse("будильник завтра в 7 по будням")) }
    func testUnknownAction() { XCTAssertThrowsError(try AlarmCommand.parse("удали будильник на 7")) }
    func testDecodedInvalidDraft() throws { let data = Data(#"{"hour":99,"minute":0,"repeatMode":"next"}"#.utf8); XCTAssertThrowsError(try JSONDecoder().decode(AlarmCommand.self, from: data).draft(now: date(9))) }
    func testRoundTrip() throws { let cmd = AlarmCommand(hour: 8, minute: 20, repeatMode: .weekend); XCTAssertEqual(try JSONDecoder().decode(AlarmCommand.self, from: JSONEncoder().encode(cmd)), cmd) }
    func testWeatherFresh() { XCTAssertTrue(WeatherFreshness.isFresh(observed: date(7), now: date(7).addingTimeInterval(1800))) }
    func testWeatherExpired() { XCTAssertFalse(WeatherFreshness.isFresh(observed: date(7), now: date(7).addingTimeInterval(1801))) }
    func testWeatherFuture() { XCTAssertFalse(WeatherFreshness.isFresh(observed: date(8), now: date(7))) }
}
