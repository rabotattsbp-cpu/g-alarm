#!/usr/bin/env bash
# Independent native UI audit, fresh simulator, no real device or account.
set -euo pipefail
cd "$(dirname "$0")/.."
[[ $(uname -s) == Darwin ]] || { echo "macOS required" >&2; exit 2; }
command -v xcodegen >/dev/null
command -v python3 >/dev/null
# Validate before provisioning. A matrix job executes one numbered pass;
# local invocations without a second argument still execute all passes.
passes="${1:-3}"
[[ "$passes" == 2 || "$passes" == 3 ]] || exit 2
if [[ $# -ge 2 ]]; then
  [[ $# == 2 && "$2" =~ ^[123]$ && "$2" -le "$passes" ]] || exit 2
  first="$2"; last="$2"
else
  first=1; last="$passes"
fi
out="$PWD/build/simulator"
mkdir -p "$out"
run=$(mktemp -d "$out/run.XXXXXX")
{
  uname -m
  xcodebuild -version
  sw_vers
  df -h .
  sysctl -n hw.memsize
} > "$run/environment.txt"
cat "$run/environment.txt"
mark() { printf '%s %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$1" | tee -a "$run/timings.txt"; }
mark runtime_selection_start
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
mark simulator_boot_start
xcrun simctl boot "$udid"
xcrun simctl bootstatus "$udid" -b
mark simulator_boot_complete
xcrun simctl status_bar "$udid" override --time "9:41" --dataNetwork wifi --wifiMode active --wifiBars 3 --cellularMode active --cellularBars 4 --batteryState discharging --batteryLevel 100
mark project_generation_start
xcodegen generate
mark project_generation_complete
# Keep existing device scheme independent. Only build simulator tests here.
printf 'requested_passes=%s\nfirst_pass=%s\nlast_pass=%s\n' "$passes" "$first" "$last" >> "$run/evidence.txt"
for i in $(seq "$first" "$last"); do
  if [[ "$i" != "$first" ]]; then
    # Successful first pass has installed the target; failure to reset is fatal.
    xcrun simctl uninstall "$udid" com.galarm.prototype
  fi
  action=test
  if [[ "$i" != "$first" ]]; then action=test-without-building; fi
  # Preserve failed result bundles and their screenshot attachments before
  # propagating the original xcodebuild failure. No successful result is forged.
  mark "pass_${i}_xcodebuild_start"
  test_status=0
  xcodebuild "$action" -project GAlarm.xcodeproj -scheme GAlarmSimulator \
    -destination "id=$udid" -derivedDataPath "$run/DerivedData" \
    -resultBundlePath "$run/pass-$i.xcresult" -parallel-testing-enabled NO \
    -test-timeouts-enabled YES -default-test-execution-time-allowance 300 \
    -maximum-test-execution-time-allowance 600 CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO \
    2>&1 | tee "$run/pass-$i.log" || test_status=$?
  mark "pass_${i}_xcodebuild_exit_$test_status"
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
  mark "pass_${i}_attachments_exported"
  # Check actual results and images, never merely a successful build or an empty artifact.
  python3 - "$run/pass-$i.log" "$run/screenshots-$i" <<'PY'
import sys, json
from pathlib import Path
log = Path(sys.argv[1]).read_text(errors="replace")
for name in ("testDisabledAlarmCreateEditRestartAndDelete", "testReadOnlyNavigationAndSettingsPersistence"):
    if not any(name in line and "passed" in line for line in log.splitlines()):
        sys.exit("Missing passed UI test: " + name)
root = Path(sys.argv[2])
manifest = json.loads((root / "manifest.json").read_text())
expected = {"01-home-before", "02-editor-before", "03-home-created",
            "04-editor-after-restart-locked", "05-home-after-delete", "06-diagnostics",
            "07-sleep", "08-command", "09-diagnostics-expired", "10-settings",
            "11-protection-before", "12-protection-after"}
found = set()
for test in manifest:
    for attachment in test["attachments"]:
        name = attachment["suggestedHumanReadableName"].split("_", 1)[0]
        if name not in expected:
            continue
        p = root / attachment["exportedFileName"]
        if p.is_file() and p.suffix.lower() == ".png" and p.stat().st_size > 1000:
            with p.open("rb") as image:
                if image.read(8) == b"\x89PNG\r\n\x1a\n":
                    found.add(name)
if found != expected:
    sys.exit("Missing named real screenshot attachments: " + str(sorted(expected - found)))
print("G SIMULATOR: two UI journeys passed; named screenshot attachments=" + str(len(found)))
PY
  printf 'pass_%s=success\n' "$i" >> "$run/evidence.txt"
done
if [[ "$first" == 1 && "$last" == "$passes" ]]; then
  echo "G SIMULATOR: $passes independent UI passes; synthetic disabled records only; physical AlarmKit not tested"
else
  echo "G SIMULATOR: independent pass $first/$passes succeeded; synthetic disabled records only; physical AlarmKit not tested"
fi
