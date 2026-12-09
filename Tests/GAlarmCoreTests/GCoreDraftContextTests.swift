import XCTest
import Foundation
@testable import GAlarmCore

final class GCoreDraftContextTests: XCTestCase {
    let now = Date(timeIntervalSince1970: 1796700000)
    func testTimeRefinementPreservesRepeat() throws {
        let context = GCoreDraftContext(command:.init(hour:7,minute:30,repeatMode:.weekdays),preparedAt:now)
        let result = try context.refine("а на восемь",now:now)
        XCTAssertEqual(result,.init(hour:8,repeatMode:.weekdays))
        XCTAssertEqual(try AlarmCommand.parse(GCoreDraftContext.canonical(result)),result)
    }
    func testRepeatRefinementPreservesTime() throws {
        let context = GCoreDraftContext(command:.init(hour:7,minute:30),preparedAt:now)
        XCTAssertEqual(try context.refine("по выходным",now:now),.init(hour:7,minute:30,repeatMode:.weekend))
        XCTAssertEqual(try context.refine("на 08:15 каждый день",now:now),.init(hour:8,minute:15,repeatMode:.daily))
        XCTAssertEqual(try context.refine("завтра",now:now),.init(hour:7,minute:30,repeatMode:.tomorrow))
    }
    func testExplicitOneShotRefinement() throws {
        let context = GCoreDraftContext(command:.init(hour:7,repeatMode:.daily),preparedAt:now)
        XCTAssertEqual(try context.refine("на 8 один раз",now:now),.init(hour:8))
        XCTAssertEqual(try context.refine("на 09:30 однократно",now:now),.init(hour:9,minute:30))
        XCTAssertThrowsError(try AlarmCommand.parse("будильник на 07:30\nпо будням"))
        XCTAssertThrowsError(try AlarmCommand.parse(String(repeating:" ",count:513)+"будильник на 7"))
    }
    func testUnsupportedAndExpiredContextRejected() {
        let context = GCoreDraftContext(command:.init(hour:7),preparedAt:now)
        for text in ["удали будильник","не на восемь","на восемь или девять","на 25:00","на 7\nкаждый день","включи все"] {
            XCTAssertThrowsError(try context.refine(text,now:now),text)
        }
        XCTAssertThrowsError(try context.refine("на 8",now:now.addingTimeInterval(301)))
        XCTAssertThrowsError(try context.refine("на 8",now:now.addingTimeInterval(-1)))
    }
    func testCanonicalAllRepeatModes() throws {
        for mode in [AlarmCommand.Repeat.next,.tomorrow,.weekdays,.weekend,.daily] {
            let cmd = AlarmCommand(hour:23,minute:59,repeatMode:mode)
            XCTAssertEqual(try AlarmCommand.parse(GCoreDraftContext.canonical(cmd)),cmd)
        }
    }
}
