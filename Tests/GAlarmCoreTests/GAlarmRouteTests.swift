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
    func testPresentationGate() {
        for editor in [false,true] { for command in [false,true] { for ringing in [false,true] { for editable in [false,true] {
            XCTAssertEqual(GAlarmRoute.canPresent(editorOpen:editor,commandOpen:command,ringing:ringing,canEdit:editable),editable && !editor && !command && !ringing)
        }}}}
    }
}
