import XCTest
@testable import GAlarmCore
final class AlarmSwipePolicyTests: XCTestCase {
    func testStrictMidpoint() {
        for width in [280.0, 320, 393, 430, 768] {
            XCTAssertFalse(AlarmSwipePolicy.shouldDelete(distance: width / 2 - 1, width: width))
            XCTAssertFalse(AlarmSwipePolicy.shouldDelete(distance: width / 2, width: width))
            XCTAssertTrue(AlarmSwipePolicy.shouldDelete(distance: width / 2 + 1, width: width))
        }
    }
    func testInvalidGeometry() {
        XCTAssertFalse(AlarmSwipePolicy.shouldDelete(distance: 100, width: 0))
        XCTAssertFalse(AlarmSwipePolicy.shouldDelete(distance: .infinity, width: 300))
        XCTAssertFalse(AlarmSwipePolicy.shouldDelete(distance: 100, width: .nan))
        XCTAssertFalse(AlarmSwipePolicy.shouldDelete(distance: -200, width: 300))
    }
}
