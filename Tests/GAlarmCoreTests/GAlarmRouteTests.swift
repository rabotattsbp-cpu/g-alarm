import XCTest
@testable import GAlarmCore
final class GAlarmRouteTests: XCTestCase {
    func testAllowedRoutes() {
        for route in [GAlarmRoute.home,.new,.command] {
            XCTAssertEqual(GAlarmRoute(url:URL(string:"galarm://"+route.rawValue)!),route)
            XCTAssertEqual(route.url?.absoluteString,"galarm://"+route.rawValue)
        }
    }
    func testRejectMutationAndMalformedURLs() {
        for raw in ["https://command","galarm://delete","galarm://new?time=07:00","galarm://command#x","galarm://new/","galarm://user@new","galarm://new:80","galarm://new/path"] {
            XCTAssertNil(GAlarmRoute(url:URL(string:raw)!),raw)
        }
    }
    func testCommandInboxInputLimits() {
        XCTAssertTrue(GAlarmRoute.acceptsCommand(""))
        XCTAssertTrue(GAlarmRoute.acceptsCommand("будильник на 07:30"))
        XCTAssertTrue(GAlarmRoute.acceptsCommand(String(repeating:"я",count:256)))
        XCTAssertFalse(GAlarmRoute.acceptsCommand(String(repeating:"я",count:257)))
        XCTAssertFalse(GAlarmRoute.acceptsCommand("a\nb"))
        for raw in [" ", "a\tb", "a\u{2028}b", "a\u{0000}b", "a\r"] {
            XCTAssertFalse(GAlarmRoute.acceptsCommand(raw), raw)
        }
    }
    func testSharedValidationParityAndEmptyLaunchException() {
        let cases = ["", " ", "будильник на 07:30", "a\tb", "a\u{2028}b", "a\u{0000}b",
                     String(repeating: "я", count: 256), String(repeating: "я", count: 257)]
        for raw in cases {
            let accepted = (try? GCoreRequest.validateRawText(raw)) != nil
            XCTAssertEqual(GAlarmRoute.isValidRawCommand(raw), accepted, raw)
            XCTAssertEqual(GAlarmRoute.acceptsCommand(raw), raw.isEmpty || accepted, raw)
        }
        XCTAssertNoThrow(try GCoreRequest.validateRawText(String(repeating: "я", count: 128), limit: 256))
        XCTAssertThrowsError(try GCoreRequest.validateRawText(String(repeating: "я", count: 129), limit: 256)) {
            XCTAssertEqual($0 as? GCoreRequest.Failure, .tooLong)
        }
    }
    func testPresentationGate() {
        for editor in [false,true] { for command in [false,true] { for ringing in [false,true] { for editable in [false,true] {
            XCTAssertEqual(GAlarmRoute.canPresent(editorOpen:editor,commandOpen:command,ringing:ringing,canEdit:editable),editable && !editor && !command && !ringing)
        }}}}
    }
}
