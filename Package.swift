// swift-tools-version: 6.0
import PackageDescription
let package = Package(name: "GAlarmCore", products: [.library(name: "GAlarmCore", targets: ["GAlarmCore"])], targets: [.target(name: "GAlarmCore"), .testTarget(name: "GAlarmCoreTests", dependencies: ["GAlarmCore"])])
