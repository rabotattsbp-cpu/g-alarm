# G Alarm — G Release Control 1.0 (app pre-release 0.25.5+255)

Cloud completion and release approval are different states. No signing, installation,
distribution, publishing, version bump or main merge is authorized by this gate.
The web preview is a separate demo, not an alarm service.

## Automated candidate control

The required release-control CI job checks exact checkout SHA, applicable job
conclusions, matched app/widget version and build, unsigned archive SHA-256 and
integrity, build evidence, each independent simulator pass, real passed test logs,
architecture and the twelve named screenshot files per pass. Missing, cancelled,
failed or ambiguous evidence fails closed. It verifies the newest same-run
artifact for each required pass after retries; it never falls back from invalid
newer evidence. The generated JSON records the run, SHA, job results and evidence
digests. The candidate ZIP contains exact tracked source, unsigned device build,
report and checksums. It is not installable, not a stable release and not an
independent off-GitHub backup. No credentials or user data are added.
The existing source 0.x preflight guard remains unchanged.

## Simulator allocation

Three independent standard Intel functional passes are required for critical changes (two for other native changes). ARM runner allocation repeatedly cancelled before setup. With user approval the functional runner policy changes, not the functional test criteria. All UI journeys, assertions, screenshots and deadlines remain mandatory. The report explicitly marks ARM simulator compatibility unverified on the current SHA; it remains a separate release blocker. Intel results do not prove ARM simulator compatibility.

## Before 1.0

Record evidence tied to the exact final candidate and signed artifact:
- [ ] Successful Xcode iOS device build and embedded widget validation.
- [ ] ARM64 simulator compatibility of the final candidate.
- [ ] Signed installation and physical iPhone QA from DEVICE-QA.md, including locked screen, reboot, Focus/silent mode, offline and actual alarm playback.
- [ ] Real-device backup encryption round trip, tamper rejection and archive recovery.
- [ ] Physical G Bridge typed shortcuts, permissions, stale results and presentation guards.
- [ ] Accessibility, SF Symbols, visual review and battery/memory measurements.
- [ ] Native update verification if implemented, or explicit documented absence.
- [ ] User approval of branding and release scope, privacy/licensing review.
- [ ] Final version/build consistency, no regressions and explicit release approval.

The cloud report always sets release_approved=false, installable=false and
physical_device_verified=false. A successful cloud report cannot authorize 1.0.
Do not remove the preflight guard to bypass QA. A stable independent backup requires
a verified working release, exact sources and a separately verified download path.

## Baseline

G Bridge cloud candidate 5167726da60aeb86708caaad0d11736a0798e8b4,
CI 48976774921: eight applicable jobs passed; 302 Linux and 305 macOS tests,
six UI journeys and 36 named screenshot attachments, unsigned device build.
This evidence belongs to the baseline, not the new Release Control SHA.
