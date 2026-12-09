import XCTest
@testable import GAlarmCore
final class AlarmEditCommandTests: XCTestCase {
    func testTimeChangePreservesOtherFields() throws {
        guard case .edit(let command) = try GCoreRequest(text: "Джи, перенеси будильник с семь тридцать на восемь пятнадцать").interpret() else { return XCTFail("edit") }
        var old = AlarmRecord(hour: 7, minute: 30, label: "Утро", days: [.monday], enabled: true)
        old.deletionLocked = true; old.tone = .dawn
        var expected = old; expected.hour = 8; expected.minute = 15
        XCTAssertEqual(try command.applying(to: command.resolve(in: [old])), expected)
    }
    func testToggleAndDuplicates() throws {
        guard case .edit(let command) = try GCoreRequest(text: "Выключи будильник на 07:30").interpret() else { return XCTFail("edit") }
        let old = AlarmRecord(hour: 7, minute: 30, enabled: true)
        XCTAssertFalse(try command.applying(to: old).enabled)
        XCTAssertThrowsError(try command.resolve(in: []))
        XCTAssertThrowsError(try command.resolve(in: [old, old]))
        XCTAssertThrowsError(try command.applying(to: AlarmRecord(hour: 9)))
    }
    func testNoAmbiguousOrDestructiveCommands() {
        for text in ["удали будильник на 7","выключи все будильники","перенеси будильник с 7 на 8 или 9","не выключи будильник на 7","выключи будильник на 7 завтра"] {
            XCTAssertThrowsError(try GCoreRequest(text: text).interpret(), text)
        }
    }
}
