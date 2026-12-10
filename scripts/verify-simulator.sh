#!/usr/bin/env bash
# Independent native UI audit, fresh simulator, no real device or account.
set -euo pipefail
cd "$(dirname "$0")/.."
[[ $(uname -s) == Darwin ]] || { echo "macOS required" >&2; exit 2; }
command -v xcodegen >/dev/null
command -v python3 >/dev/null
out="$PWD/build/simulator"
mkdir -p "$out"
run=$(mktemp -d "$out/run.XXXXXX")
xcrun simctl list -j devices available > "$run/available-devices.json"
# Choose an installed iOS 26+ iPhone runtime, never download one or use paid runners.
selection=$(python3 - "$run/available-devices.json" <<'PY'
import json, sys
data = json.load(open(sys.argv[1]))["devices"]
choices = []
for runtime, devices in data.items():
    if ".iOS-" not in runtime:
        continue
    try:
        version = tuple(map(int, runtime.rsplit(".iOS-", 1)[1].split("-")))
    except ValueError:
        continue
    if not version or version[0] < 26:
        continue
    for device in devices:
        if not device.get("isAvailable") or not device["name"].startswith("iPhone"):
            continue
        kind = device.get("deviceTypeIdentifier")
        if not kind:
            continue
        preferred = device["name"] in ("iPhone 17", "iPhone 16", "iPhone 17 Pro", "iPhone 16 Pro")
        choices.append((version, preferred, device["name"], runtime, kind))
if not choices:
    sys.exit("No installed iOS 26+ iPhone simulator; UI audit cannot pass")
_, _, name, runtime, kind = max(choices)
print(runtime + " " + kind)
PY
)
read -r runtime kind <<< "$selection"
udid=$(xcrun simctl create "GAlarm-CI-$(basename "$run")" "$kind" "$runtime")
cleanup() {
  xcrun simctl shutdown "$udid" >/dev/null 2>&1 || true
  xcrun simctl delete "$udid" >/dev/null 2>&1 || true
}
trap cleanup EXIT
printf 'commit=%s\nruntime=%s\ndevice_type=%s\nphysical_device=false\nreal_alarm_delivery_tested=false\n' "$(git rev-parse HEAD)" "$runtime" "$kind" > "$run/evidence.txt"
xcrun simctl boot "$udid"
xcrun simctl bootstatus "$udid" -b
xcrun simctl status_bar "$udid" override --time "9:41" --dataNetwork wifi --wifiMode active --wifiBars 3 --cellularMode active --cellularBars 4 --batteryState discharging --batteryLevel 100
xcodegen generate
# Keep existing device scheme independent. Only build simulator tests here.
passes="${1:-3}"
[[ "$passes" == 2 || "$passes" == 3 ]] || exit 2
for i in $(seq 1 "$passes"); do
  if [[ "$i" != 1 ]]; then
    # Successful first pass has installed the target; failure to reset is fatal.
    xcrun simctl uninstall "$udid" com.galarm.prototype
  fi
  action=test
  if [[ "$i" != 1 ]]; then action=test-without-building; fi
  # Preserve failed result bundles and their screenshot attachments before
  # propagating the original xcodebuild failure. No successful result is forged.
  test_status=0
  xcodebuild "$action" -project GAlarm.xcodeproj -scheme GAlarmSimulator \
    -destination "id=$udid" -derivedDataPath "$run/DerivedData" \
    -resultBundlePath "$run/pass-$i.xcresult" -parallel-testing-enabled NO \
    -test-timeouts-enabled YES -default-test-execution-time-allowance 300 \
    -maximum-test-execution-time-allowance 600 CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO \
    2>&1 | tee "$run/pass-$i.log" || test_status=$?
  export_status=0
  mkdir -p "$run/screenshots-$i"
  if [[ -d "$run/pass-$i.xcresult" ]]; then
    xcrun xcresulttool export attachments --path "$run/pass-$i.xcresult" --output-path "$run/screenshots-$i" || export_status=$?
  else
    echo "Missing XCTest result bundle" >&2
    export_status=1
  fi
  if [[ "$test_status" != 0 ]]; then
    printf 'pass_%s=failure; test_exit=%s; export_exit=%s\n' "$i" "$test_status" "$export_status" >> "$run/evidence.txt"
    exit "$test_status"
  fi
  [[ "$export_status" == 0 ]] || exit "$export_status"
  # Check actual results and images, never merely a successful build or an empty artifact.
  python3 - "$run/pass-$i.log" "$run/screenshots-$i" <<'PY'
import sys
from pathlib import Path
log = Path(sys.argv[1]).read_text(errors="replace")
for name in ("testDisabledAlarmCreateEditRestartAndDelete", "testReadOnlyNavigationAndSettingsPersistence"):
    if not any(name in line and "passed" in line for line in log.splitlines()):
        sys.exit("Missing passed UI test: " + name)
images = [p for p in Path(sys.argv[2]).rglob("*.png") if p.stat().st_size > 1000]
if len(images) < 10:
    sys.exit("Expected at least ten real screenshot attachments; found " + str(len(images)))
print("G SIMULATOR: two UI journeys passed; screenshot attachments=" + str(len(images)))
PY
  printf 'pass_%s=success\n' "$i" >> "$run/evidence.txt"
done
echo "G SIMULATOR: $passes independent UI passes; synthetic disabled records only; physical AlarmKit not tested"
