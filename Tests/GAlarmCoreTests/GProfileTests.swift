import XCTest
import Foundation
@testable import GAlarmCore
final class GProfileTests: XCTestCase {
    func testPortableRoundTrip() throws {
        let profile=GProfile(toneKey:"breeze",snoozeMinutes:10,sleepMinutes:450,sleepPreparation:20,calendarPreparation:60,travelMinutes:45,haptics:false)
        XCTAssertEqual(try GProfile.decode(profile.encode()),profile)
        XCTAssertEqual(profile.alarmDefaults.tone,.breeze)
        XCTAssertEqual(profile.lead?.total,105)
        let json=try XCTUnwrap(JSONSerialization.jsonObject(with:profile.encode()) as? [String:Any])
        XCTAssertEqual(Set(json.keys),Set(["version","kind","toneKey","snoozeMinutes","sleepMinutes","sleepPreparation","calendarPreparation","travelMinutes","haptics"]))
    }
    func testInvalidProfiles() throws {
        for p in [GProfile(toneKey:"unknown"),GProfile(snoozeMinutes:7),GProfile(sleepMinutes:481),GProfile(sleepPreparation:65),GProfile(calendarPreparation:0),GProfile(travelMinutes:181)] {
            XCTAssertThrowsError(try p.encode())
        }
        let bytes=try GProfile().encode()
        var json=try XCTUnwrap(JSONSerialization.jsonObject(with:bytes) as? [String:Any])
        json["version"]=2
        XCTAssertThrowsError(try GProfile.decode(JSONSerialization.data(withJSONObject:json)))
        json["version"]=1; json["kind"]="other"
        XCTAssertThrowsError(try GProfile.decode(JSONSerialization.data(withJSONObject:json)))
        XCTAssertThrowsError(try GProfile.decode(Data(repeating:0,count:GProfile.maxBytes+1)))
    }
}
