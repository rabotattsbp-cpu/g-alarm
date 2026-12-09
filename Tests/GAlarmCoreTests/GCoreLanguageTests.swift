import XCTest
@testable import GAlarmCore
final class GCoreLanguageTests: XCTestCase {
    func testSpokenMinutes() throws {
        XCTAssertEqual(try AlarmCommand.parse("Джи, разбуди меня в семь тридцать по будням"), .init(hour: 7, minute: 30, repeatMode: .weekdays))
        XCTAssertEqual(try AlarmCommand.parse("будильник на двадцать три пятьдесят девять"), .init(hour: 23, minute: 59))
        XCTAssertEqual(try AlarmCommand.parse("разбуди в семь ноль пять"), .init(hour: 7, minute: 5))
        XCTAssertEqual(try AlarmCommand.parse("будильник на 7 часов 30 минут"), .init(hour: 7, minute: 30))
    }
    func testVariants() throws {
        XCTAssertEqual(try AlarmCommand.parse("будильник на 9 : 15 в выходные"), .init(hour: 9, minute: 15, repeatMode: .weekend))
        XCTAssertEqual(try AlarmCommand.parse("будильник на 8 ежедневно"), .init(hour: 8, repeatMode: .daily))
        XCTAssertEqual(try AlarmCommand.parse("будильник на семь тридцать вечера"), .init(hour: 19, minute: 30))
    }
    func testRejectAmbiguity() {
        for input in ["не ставь будильник на семь тридцать","будильник на семь тридцать или восемь","будильник на 7 минут","будильник на 7 60","удали будильник на 7","будильник на 7:30 20"] {
            XCTAssertThrowsError(try AlarmCommand.parse(input), input)
        }
    }
    func testReadOnlyQuery() throws {
        XCTAssertEqual(try GCoreRequest(text: "Джи, когда следующий будильник?").interpret(), .upcoming)
        XCTAssertThrowsError(try GCoreRequest(text: "когда следующий будильник").prepare())
        XCTAssertEqual(try GCoreRequest(text: "будильник на 07:30").interpret(), .prepare(.init(hour: 7, minute: 30)))
        XCTAssertThrowsError(try GCoreRequest(text: "когда следующий будильник и удали его").interpret())
    }
}
