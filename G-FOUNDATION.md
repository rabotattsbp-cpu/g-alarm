# GFoundation — G Guardian & G Performance 0.1
Local, portable Swift policy module. No dependency on G Alarm, AlarmKit, UIKit, network, storage or external libraries.
- Guardian: deterministic diagnostic precedence; never schedules, cancels, rewrites or repairs alarms. Verified means current observations match, not actual playback.
- Performance: gate optional work during foreground/critical activity and cap failure retry delays at one hour (15/30/60 min). No own timers or background work. Never use to throttle alarm scheduling, archive writes, recovery or required system checks.
- G Alarm uses pinned, byte-identical source copies, so runtime and build do not depend on network access or g-core availability. Sync only after explicit review and regression tests.
- Run `swift test --package-path Modules/GFoundation` twice, plus independent policy tests. G Alarm's existing critical CI is unchanged.
- No claims of actual battery improvement or physical-device readiness until measured. No publication or paid resources required.

Pinned source: a57e08817316d87cbb8eac474a68a7b992d5b1d0
