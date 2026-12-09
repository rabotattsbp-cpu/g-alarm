# G Alarm Native 0.25.5 — build and device validation

This is a native SwiftUI iOS 26+ project, not the web preview. Source branch: native-0.9.
The Linux pipeline verifies the core and Swift syntax and publishes a private source ZIP only.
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
Linux checks run twice. The native source archive includes codemagic.yaml. The native app and extension still require a real iOS SDK build, signing and the full physical-device QA matrix. The web preview is separately published and is not an installable alarm service. No paid build or distribution has been initiated.

## Candidate evidence
The private native-source artifact includes SHA-256 and SOURCE-REVISION.txt alongside the source ZIP. Keep the revision file with the extracted sources for provenance. The macOS build writes build-evidence.txt with actual bundle versions, SDK and revision, explicitly unsigned and device_qa=false. The shared GAlarmRoute source is compiled into both the app and widget. macOS 14+ is required for the Swift package's CryptoKit test environment. A blocked incoming command is discarded rather than replacing an active sheet; invoke it again when the screen is free.

## GitHub Actions — guarded private native CI
- Use the existing Verify iOS (unsigned) workflow on branch native-0.9. The original Linux core checks run twice in the pinned Swift 6.2.1 container. No publication or signing occurs. The workflow never runs its native jobs on main.
- Before enabling any hosted job, verify available included usage and set a GitHub Actions budget with Stop usage when budget limit is reached enabled and no paid overage. This is an account-level requirement; repository variables are opt-in switches, not spending caps. Do not enable them unless the account is protected against paid usage.
- Set repository Actions variable G_NATIVE_FREE_CI=enabled only after that verification. Select native-0.9 in Actions > Verify iOS (unsigned) > Run workflow; subsequent native branch pushes run the two Linux passes.
- Optional macOS build: additionally set G_NATIVE_IOS_FREE_CI=enabled only when the included quota is sufficient for macOS and artifact storage. It runs only on explicit manual dispatch after both Linux passes succeed. macOS runs core tests twice, the existing SDK build and bundle validation, and retains private unsigned build evidence for one day. Remove the opt-in variable after the run. No paid runners or subscriptions are configured here. The unsigned archive cannot be installed without signing.
- If either opt-in is absent, the corresponding hosted job is skipped; skipped jobs are not passed tests. Keep release gate closed until real evidence exists.

## CI activation — 2026-12-09
The account owner confirmed an existing zero-dollar Actions budget with stop-usage enabled, no payment method, and creation of the G_NATIVE_FREE_CI repository variable. This documentation-only commit requests the first guarded Linux double audit on GitHub. Results must be verified from job logs; iOS build remains a separate opt-in.
