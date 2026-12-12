#!/usr/bin/env bash
# Exact upstream XcodeGen version used in CI 49013221496. MIT; no vendored binary.
# Source: https://github.com/yonaskolb/XcodeGen/releases/tag/2.49.0
# Digest verified from the official GitHub release asset metadata.
set -euo pipefail
[[ "$(uname -s)" == Darwin ]]
: "${RUNNER_TEMP:?GitHub hosted runner temporary directory required}"
: "${GITHUB_PATH:?GitHub Actions path file required}"
version=2.49.0
digest=ae5598b33a19ad1e23e775d6648f97375c3529c970905f489358a21055b65e53
root=$(mktemp -d "$RUNNER_TEMP/galarm-xcodegen.XXXXXX")
archive="$root/xcodegen.zip"
echo "G TOOLCHAIN: download pinned XcodeGen $version"
curl --fail --location --silent --show-error --proto '=https' --proto-redir '=https' \
  --connect-timeout 15 --max-time 120 --retry 2 --retry-max-time 180 \
  "https://github.com/yonaskolb/XcodeGen/releases/download/$version/xcodegen.zip" \
  --output "$archive"
printf '%s  %s\n' "$digest" "$archive" | shasum -a 256 -c -
unzip -q "$archive" -d "$root"
prefix="$root/xcodegen"
binary="$prefix/bin/xcodegen"
[[ -x "$binary" && -d "$prefix/share/xcodegen/SettingPresets" && -f "$prefix/LICENSE" ]]
xcrun lipo -archs "$binary" | grep -qw "$(uname -m)"
actual=$("$binary" --version)
printf '%s\n' "$actual"
[[ "$actual" == "Version: $version" || "$actual" == "$version" ]]
printf '%s\n' "$prefix/bin" >> "$GITHUB_PATH"
echo "G TOOLCHAIN: pinned XcodeGen ready (SHA-256 $digest)"
