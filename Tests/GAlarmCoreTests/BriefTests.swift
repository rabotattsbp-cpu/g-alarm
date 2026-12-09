import XCTest
@testable import GAlarmCore
import Foundation
final class BriefTests: XCTestCase {
    private var cal: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(secondsFromGMT: 0)!; return c }
    private func date(_ h: Int, day: Int = 7) -> Date { cal.date(from: DateComponents(year: 2026, month: 12, day: day, hour: h))! }
    private func event(_ name: String, _ start: Int, _ end: Int, day: Int = 7) -> BriefEvent { .init(title: name, start: date(start, day: day), end: date(end, day: day)) }
    private func brief(_ events: [BriefEvent]) -> MorningBrief { .make(now: date(8), calendar: cal, source: .available(events)) }
    func testUnavailableNotEmpty() { let b = MorningBrief.make(now: date(8), calendar: cal, source: .unavailable); XCTAssertEqual(b.calendarLine, "Календарь недоступен"); XCTAssertTrue(b.eventLines.isEmpty) }
    func testEmpty() { XCTAssertEqual(brief([]).calendarLine, "На оставшуюся часть дня событий нет") }
    func testChronological() { XCTAssertEqual(brief([event("Б", 11, 12),event("А", 9, 10)]).eventLines, ["09:00: А", "11:00: Б"]) }
    func testPastIgnored() { XCTAssertTrue(brief([event("Прошло", 5, 8)]).eventLines.isEmpty) }
    func testTomorrowIgnored() { XCTAssertTrue(brief([event("Завтра", 9, 10, day: 8)]).eventLines.isEmpty) }
    func testOngoing() { XCTAssertEqual(brief([event("Встреча", 7, 9)]).eventLines, ["Уже идёт: Встреча"]) }
    func testAllDay() { let all = BriefEvent(title: "Праздник", start: date(0), end: date(0, day: 8), allDay: true); XCTAssertEqual(brief([event("Встреча",9,10),all]).eventLines.first, "Весь день: Праздник") }
    func testLimit() { let b = brief((9...13).map { event("Дело", $0, $0+1) }); XCTAssertEqual(b.eventLines.count,3); XCTAssertEqual(b.calendarLine,"Событий в календаре: 5, первые три") }
    func testInvalidDuration() { XCTAssertTrue(brief([event("Ошибка",10,9)]).eventLines.isEmpty) }
    func testEmptyTitle() { XCTAssertEqual(brief([event("  \n ",9,10)]).eventLines,["09:00: Без названия"]) }
    func testLongTitle() { XCTAssertEqual(brief([event(String(repeating:"а",count:200),9,10)]).eventLines[0].count,107) }
    func testSpeech() { XCTAssertTrue(brief([event("Встреча",9,10)]).speech.contains("Доброе утро")) }
    func testWordHour() throws { XCTAssertEqual(try AlarmCommand.parse("Джи, разбуди меня завтра в семь утра"), .init(hour:7,repeatMode:.tomorrow)) }
    func testEvening() throws { XCTAssertEqual(try AlarmCommand.parse("будильник на восемь вечера"), .init(hour:20)) }
    func testCompoundHour() throws { XCTAssertEqual(try AlarmCommand.parse("будильник на двадцать три"), .init(hour:23)) }
    func testNumericMorning() throws { XCTAssertEqual(try AlarmCommand.parse("будильник на 7:30 утра"), .init(hour:7,minute:30)) }
    func testContradictoryPeriod() { XCTAssertThrowsError(try AlarmCommand.parse("будильник на 19 утра")); XCTAssertThrowsError(try AlarmCommand.parse("будильник на 12 вечера")) }
    func testWordAmbiguity() { XCTAssertThrowsError(try AlarmCommand.parse("будильник на семь или восемь")) }
    func testGCoreRoundTrip() throws { let r = GCoreRequest(text:"будильник на 7"); XCTAssertEqual(try JSONDecoder().decode(GCoreRequest.self,from:JSONEncoder().encode(r)).prepare(), .init(hour:7)) }
    func testGCoreWrongVersion() throws { let r = try JSONDecoder().decode(GCoreRequest.self,from:Data(#"{"version":2,"action":"alarm.prepare","text":"будильник на 7"}"#.utf8)); XCTAssertThrowsError(try r.prepare()) }
    func testGCoreWrongAction() throws { let r = try JSONDecoder().decode(GCoreRequest.self,from:Data(#"{"version":1,"action":"alarm.execute","text":"будильник на 7"}"#.utf8)); XCTAssertThrowsError(try r.prepare()) }
    func testGCoreLong() { XCTAssertThrowsError(try GCoreRequest(text:String(repeating:"a",count:513)).prepare()) }
}
