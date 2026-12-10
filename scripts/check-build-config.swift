import Foundation

// Source preflight, not proof of an iOS build or successful device QA.
func require(_ condition: Bool, _ message: String) {
    if !condition { FileHandle.standardError.write(Data(("BUILD CONFIG: " + message + "\n").utf8)); exit(1) }
}
func read(_ path: String) throws -> String { try String(contentsOfFile:path,encoding:.utf8) }
func captures(_ pattern: String, _ text: String) throws -> [String] {
    let re = try NSRegularExpression(pattern:pattern,options:[.anchorsMatchLines])
    return re.matches(in:text,range:NSRange(text.startIndex...,in:text)).compactMap { Range($0.range(at:1),in:text).map { String(text[$0]) } }
}
let config = try read("project.yml")
let magic = try read("codemagic.yaml")
let versions = try captures(#"^\s*MARKETING_VERSION:\s*'([0-9]+\.[0-9]+\.[0-9]+)'\s*$"#,config)
let builds = try captures(#"^\s*CURRENT_PROJECT_VERSION:\s*'([0-9]+)'\s*$"#,config)
require(versions.count == 2 && Set(versions).count == 1,"app and widget versions must match")
require(builds.count == 2 && Set(builds).count == 1,"app and widget build numbers must match")
let version = versions[0]
require((Int(builds[0]) ?? 0) > 0,"invalid build number")
let names = try captures(#"GAlarm-Native-([0-9]+\.[0-9]+\.[0-9]+)-unsigned\.ipa"#,magic)
require(!names.isEmpty && Set(names) == [version],"IPA artifact names must match version")
require(config.contains("PRODUCT_BUNDLE_IDENTIFIER: com.galarm.prototype.liveactivity"),"widget bundle identifier changed")
require(config.contains("NSExtensionPointIdentifier: com.apple.widgetkit-extension"),"widget extension type missing")
require(config.contains("NSSupportsLiveActivities: true"),"Live Activities setting missing")
require(config.contains("NSAlarmKitUsageDescription:"),"AlarmKit usage description missing")
require(config.contains("      - Sources/GAlarmCore/GAlarmRoute.swift"),"widget must use shared route source")
require(config.contains("APPLICATION_EXTENSION_API_ONLY: YES"),"widget extension safety setting missing")
let package = try read("Package.swift")
require(package.contains(".macOS(.v14)"),"macOS core crypto test deployment target missing")
require(!config.contains("UIBackgroundModes") && !config.contains("NSAllowsArbitraryLoads") && !config.contains("NSLocationWhenInUseUsageDescription") && !config.contains("NSLocationAlways"),"unexpected background mode, insecure transport or location permission")
require(version.hasPrefix("0."),"1.0 release blocked pending documented physical iPhone QA and explicit release approval")
// The widget compiles this single shared file, not the whole core module.
let routeCheck = Process()
routeCheck.executableURL = URL(fileURLWithPath: "/usr/bin/env")
routeCheck.arguments = ["swiftc", "-typecheck", "Sources/GAlarmCore/GAlarmRoute.swift"]
try routeCheck.run()
routeCheck.waitUntilExit()
require(routeCheck.terminationReason == .exit && routeCheck.terminationStatus == 0,
        "shared route must typecheck independently of app/core parser")
print("Standalone shared route typecheck passed")
print("BUILD CONFIG VERIFIED: \(version) (\(builds[0])); pre-release only; device QA NOT VERIFIED")
