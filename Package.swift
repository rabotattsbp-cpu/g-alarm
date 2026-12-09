// swift-tools-version: 6.0
import PackageDescription
let package = Package(name: "GAlarmCore", platforms: [.macOS(.v14), .iOS("26.0")], products: [.library(name: "GAlarmCore", targets: ["GAlarmCore"])], targets: [.target(name: "GAlarmCore"), .testTarget(name: "GAlarmCoreTests", dependencies: ["GAlarmCore"])])
