import XCTest
@testable import GAlarmCore
final class GMotionTests: XCTestCase {
    func testRevealAndClose() {
        XCTAssertEqual(GMotion.settle(dx:-27,dy:0,width:300,revealed:false,allowed:true),.closed)
        XCTAssertEqual(GMotion.settle(dx:-28,dy:0,width:300,revealed:false,allowed:true),.revealed)
        XCTAssertEqual(GMotion.settle(dx:27,dy:0,width:300,revealed:true,allowed:true),.revealed)
        XCTAssertEqual(GMotion.settle(dx:28,dy:0,width:300,revealed:true,allowed:true),.closed)
    }
    func testDeleteThresholdAndLock() {
        XCTAssertEqual(GMotion.settle(dx:-150,dy:0,width:300,revealed:false,allowed:true),.revealed)
        XCTAssertEqual(GMotion.settle(dx:-151,dy:0,width:300,revealed:false,allowed:true),.delete)
        XCTAssertEqual(GMotion.settle(dx:-151,dy:0,width:300,revealed:false,allowed:false),.closed)
    }
    func testInvalidAndVerticalGestures() {
        XCTAssertEqual(GMotion.settle(dx:-200,dy:250,width:300,revealed:false,allowed:true),.closed)
        XCTAssertEqual(GMotion.settle(dx:0,dy:100,width:300,revealed:true,allowed:true),.revealed)
        XCTAssertEqual(GMotion.settle(dx:-200,dy:0,width:0,revealed:false,allowed:true),.closed)
        XCTAssertEqual(GMotion.settle(dx:.nan,dy:0,width:300,revealed:false,allowed:true),.closed)
    }
}
