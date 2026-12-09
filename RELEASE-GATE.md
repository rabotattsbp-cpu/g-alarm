# G Alarm — release gate (pre-release 0.25.5)

This branch is not 1.0 and is not approved for distribution.
Source CI must pass all core tests twice, Swift parsing, symbol inventory and build-configuration checks.
The web preview is a separate demo, not an alarm service.

Before approval of 1.0, record evidence tied to the exact candidate commit:
- [ ] Successful Xcode iOS device build and embedded widget validation.
- [ ] Signed installation and physical iPhone QA from DEVICE-QA.md, including locked screen, reboot, Focus/silent mode, offline and actual alarm playback.
- [ ] Real-device backup encryption round trip, tamper rejection and archive recovery.
- [ ] Accessibility, SF Symbols, visual review and battery/memory measurements.
- [ ] User approval of branding and release scope, privacy/licensing review.
- [ ] Final version/build consistency, no regressions and explicit release approval.

No box may be marked based only on Linux Swift tests or parsing. The source preflight deliberately rejects a 1.x version until the release guard is explicitly revised after evidence and approval. Do not remove the guard to bypass QA.
