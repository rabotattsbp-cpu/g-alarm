#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ $(uname -s) != Darwin ]]; then echo 'macOS and Xcode with iOS 26+ SDK required' >&2; exit 2; fi
command -v xcodegen >/dev/null || { echo 'Install XcodeGen first' >&2; exit 2; }
xcodebuild -version
xcodebuild -showsdks
swift test
xcodegen generate
xcodebuild -project GAlarm.xcodeproj -scheme GAlarm -configuration Debug -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO build
