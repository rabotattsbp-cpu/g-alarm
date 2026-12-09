#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ $(uname -s) != Darwin ]]; then
  echo 'macOS and Xcode with iOS 26+ SDK required; Linux is not an iOS build environment.' >&2
  exit 2
fi
command -v xcodegen >/dev/null || { echo 'Install XcodeGen first' >&2; exit 2; }
command -v xcodebuild >/dev/null || { echo 'Install and select full Xcode first' >&2; exit 2; }
xcodebuild -version
sdk=$(xcrun --sdk iphoneos --show-sdk-version)
major=${sdk%%.*}
[[ $major =~ ^[0-9]+$ && $major -ge 26 ]] || { echo "iOS 26+ SDK required, found $sdk" >&2; exit 2; }
xcodegen --version
swift scripts/check-build-config.swift
swift test
xcodegen generate
out="$PWD/build/native"
mkdir -p "$out"
run=$(mktemp -d "$out/run.XXXXXX")
xcodebuild -project GAlarm.xcodeproj -scheme GAlarm -configuration Debug \
  -destination 'generic/platform=iOS' -derivedDataPath "$run/DerivedData" \
  -resultBundlePath "$run/Build.xcresult" CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO build \
  2>&1 | tee "$run/build.log"
app="$run/DerivedData/Build/Products/Debug-iphoneos/GAlarm.app"
widget="$app/PlugIns/GAlarmLiveActivity.appex"
[[ -d "$app" && -d "$widget" ]] || { echo 'Missing application or embedded widget' >&2; exit 3; }
get() { /usr/bin/plutil -extract "$2" raw -o - "$1"; }
app_info="$app/Info.plist"
widget_info="$widget/Info.plist"
for plist in "$app_info" "$widget_info"; do /usr/bin/plutil -lint "$plist"; done
app_id=$(get "$app_info" CFBundleIdentifier)
widget_id=$(get "$widget_info" CFBundleIdentifier)
[[ "$widget_id" == "$app_id".* ]]
[[ $(get "$app_info" CFBundleShortVersionString) == "$(get "$widget_info" CFBundleShortVersionString)" ]]
[[ $(get "$app_info" CFBundleVersion) == "$(get "$widget_info" CFBundleVersion)" ]]
expected_version=$(sed -nE "s/^[[:space:]]*MARKETING_VERSION: '([^']+)'[[:space:]]*$/\\1/p" project.yml | head -n 1)
expected_build=$(sed -nE "s/^[[:space:]]*CURRENT_PROJECT_VERSION: '([^']+)'[[:space:]]*$/\\1/p" project.yml | head -n 1)
[[ $(get "$app_info" CFBundleShortVersionString) == "$expected_version" ]]
[[ $(get "$app_info" CFBundleVersion) == "$expected_build" ]]
[[ $(get "$app_info" NSSupportsLiveActivities) == true ]]
[[ -n $(get "$app_info" NSAlarmKitUsageDescription) ]]
[[ -n $(get "$app_info" NSCalendarsFullAccessUsageDescription) ]]
[[ -n $(get "$app_info" NSSpeechRecognitionUsageDescription) ]]
[[ -n $(get "$app_info" NSMicrophoneUsageDescription) ]]
[[ $(get "$app_info" CFBundleURLTypes.0.CFBundleURLSchemes.0) == galarm ]]
[[ $(get "$widget_info" NSExtension.NSExtensionPointIdentifier) == com.apple.widgetkit-extension ]]
for key in UIBackgroundModes NSLocationWhenInUseUsageDescription NSLocationAlwaysUsageDescription NSLocationAlwaysAndWhenInUseUsageDescription NSAppTransportSecurity.NSAllowsArbitraryLoads; do
  if get "$app_info" "$key" >/dev/null 2>&1; then echo "Unexpected app permission/configuration: $key" >&2; exit 3; fi
done
for bundle in "$app" "$widget"; do
  binary="$bundle/$(get "$bundle/Info.plist" CFBundleExecutable)"
  [[ -f "$binary" ]]
  xcrun lipo -archs "$binary" | grep -qw arm64
done
/usr/bin/ditto -c -k --keepParent "$app" "$run/GAlarm-unsigned-app.zip"
(
  cd "$run"
  shasum -a 256 GAlarm-unsigned-app.zip > GAlarm-unsigned-app.zip.sha256
)
{
  printf 'version=%s\nbuild=%s\nsdk=%s\n' "$expected_version" "$expected_build" "$sdk"
  printf 'app_bundle=%s\nwidget_bundle=%s\n' "$app_id" "$widget_id"
  if [[ -f SOURCE-REVISION.txt ]]; then cat SOURCE-REVISION.txt; elif command -v git >/dev/null && git rev-parse --verify HEAD >/dev/null 2>&1; then printf 'commit=%s\n' "$(git rev-parse HEAD)"; else echo 'commit=unverified'; fi
  echo 'signed=false'
  echo 'device_qa=false'
} > "$run/build-evidence.txt"
echo "Unsigned device build and embedded extension validated: $run/GAlarm-unsigned-app.zip"
echo 'This unsigned archive is NOT installable on iPhone; sign through Xcode before device tests.'
