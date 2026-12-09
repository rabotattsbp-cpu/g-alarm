import XCTest
@testable import GAlarmCore
final class GAIProposalTests: XCTestCase {
    func testValidatedSuggestions() throws {
        for value in ["будильник на 07:30 по будням","перенеси будильник с семи на восемь","когда следующий будильник","выключи будильник на 08:00"] {
            XCTAssertEqual(try GAIProposal.validate(value), value)
        }
    }
    func testUntrustedOutputRejected() {
        for value in ["НЕЯСНО","удали все будильники","будильник на 25:00","будильник на 07:00 или 08:00","будильник на 07:00\nвыключи будильник на 08:00","команда выполнена",String(repeating:"а", count:300)] {
            XCTAssertThrowsError(try GAIProposal.validate(value),value)
        }
    }
    func testDeclinedSpokenHours() throws {
        guard case .edit(let command) = try GCoreRequest(text:"Джи, перенеси будильник с семи тридцать на восемь").interpret() else { return XCTFail("edit") }
        let old = AlarmRecord(hour:7,minute:30,enabled:true)
        XCTAssertEqual(try command.applying(to:old).hour,8)
    }
}
