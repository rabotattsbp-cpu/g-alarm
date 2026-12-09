# G Alarm Native 0.25.5 — build and device validation

This is a native SwiftUI iOS 26+ project, not the web preview. Source branch: native-0.9.
Linux CI verifies core behavior, Swift syntax and build configuration; it does not prove a native iOS build.
A green Linux pipeline does not establish iOS compilation, installation or alarm behavior.

## Build on a Mac
1. Install Xcode with iOS 26+ SDK and XcodeGen. Select the full Xcode toolchain.
2. Run `bash scripts/verify-ios.sh` from the extracted source directory.
3. The script runs unit tests, generates the project, compiles for a real iOS device without signing,
   checks the embedded widget, bundle IDs, versions, usage descriptions, Live Activities and arm64 binaries.
4. A successful build writes an unsigned app ZIP, its SHA-256, build log and result bundle under build/native.
   The unsigned ZIP is not an installable IPA.
5. For installation, open GAlarm.xcodeproj in Xcode. Select your own signing team for both targets,
   choose unique matching bundle IDs if required, connect your iPhone and run the GAlarm scheme.
   Verify the embedded extension is signed correctly. No credentials should be stored in this repository.
6. Run every mandatory scenario in DEVICE-QA.md with a separate backup alarm. Keep pre-alert and snooze
   disabled by default until the device tests succeed.

## GitLab runner (optional)
Register a user-provided macOS shell runner tagged galarm-macos on a trusted Mac.
Install Xcode and XcodeGen on it first. Set G_ALARM_NATIVE_RUNNER=enabled for an explicitly initiated
pipeline and start ios-native-build manually. Do not use shared paid macOS capacity without approval.
Hosted macOS runners are documented at https://docs.gitlab.com/ci/runners/hosted_runners/macos/ .
No paid runner is requested by this configuration.

## Release gate
A real iOS SDK build, valid device signature and successful physical iPhone tests are required before
marking the native app ready. A source ZIP, simulator build or Linux tests alone are insufficient.
No App Store or TestFlight upload is configured.

## Current readiness
Critical changes run three core checks plus regression and stress tests. Signed installation and the full physical-device QA matrix remain required; check actual CI evidence for each candidate. The web preview is separately published and is not an installable alarm service. No paid build or distribution has been initiated.

## Candidate evidence
Historical native-source artifacts include SHA-256 and SOURCE-REVISION.txt alongside the source ZIP. Treat artifacts and logs in this public repository as public. Keep the revision file with the extracted sources for provenance. The macOS build writes build-evidence.txt with actual bundle versions, SDK and revision, explicitly unsigned and device_qa=false. The shared GAlarmRoute source is compiled into both the app and widget. macOS 14+ is required for the Swift package's CryptoKit test environment. A blocked incoming command is discarded rather than replacing an active sheet; invoke it again when the screen is free.

## GitHub Actions — adaptive public native CI (G Registry 1.4)
- The repository is public as verified on 2026-12-09. Standard ubuntu-24.04, macos-26 and macos-26-intel GitHub-hosted runners are free for public repositories and do not consume private-repository included compute usage. No per-run quota confirmation is needed while those conditions hold. Keep the existing G_NATIVE_FREE_CI=enabled opt-in (no new variable needed) and the account's zero-dollar stop-usage budget unchanged; the variable is not a spending cap. No larger or paid-only runners, signing or publishing.
- On native-0.9 pushes the small classifier inspects the complete before/head diff, not filenames guessed from the commit message. Manual dispatch selects critical native verification. Unknown history, deletions of policy documents and unknown/global paths select full verification.
- Allowlisted documentation: independent patch and UTF-8 content checks, no heavy jobs. Only specifically allowlisted UI paths select medium risk. Known isolated core paths select large risk. Security, persistence, system alarms, release, CI and unclassified changes are critical.
- Native changes: two complete core passes and existing source preflight; large and critical add independent regression audit; critical adds a third full pass and stress audit. macOS unsigned device build automatically follows successful native checks, with two macOS core passes (three for critical). Preview changes are checked separately without publishing, with three browser passes for critical changes.
- Public standard compute is free, but capacity, concurrency, storage and other service limits still apply. If the repository becomes private again, restore the previous quota check. A budget block, skipped job, cancellation or failed test is not a successful check. Do not retry endlessly or disable the release gate. Real iPhone signing, physical-device QA, accessibility, battery tests and release approval remain mandatory. No change to public Pages.
- Previous Linux evidence: run 48228345098, source commit 10dc4889e1c6a4dfc4d9a27882e1b91e9151a3cb, two passes of 234 tests, zero failures. This is not evidence that the new adaptive workflow or iOS build has passed.
- Candidate 114ed249: Actions run 48259942750, Linux 767/767 and three browser passes completed successfully; macOS cancelled twice before runner allocation, no candidate iOS artifact. Retrying only that job on 2026-12-09 returned an action error; no third attempt was created. Exact cancellation reason is unverified. Keep all release gates intact.
- Public CI evidence is not private: do not upload secrets, personal data or signed user binaries. Standard-runner documentation: https://docs.github.com/en/actions/concepts/billing-and-usage .
- Runner recovery: use standard `macos-26-intel` instead of `macos-26` after two cancellations before allocation. GitHub lists both as free standard runners for public repositories. The Intel image provides Xcode 26 and iOS 26+ SDK; the existing build script must still validate a real arm64 iPhone binary and embedded extension. No core tests, release gates, timeouts, permission guards, artifact retention or signing settings were relaxed. Actual allocation and successful compilation remain to be verified for this commit. No automatic fallback loop or paid runner. References: https://docs.github.com/en/actions/reference/runners/github-hosted-runners and https://github.com/actions/runner-images/blob/main/images/macos/macos-26-Readme.md .
