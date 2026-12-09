# GFoundation — G Guardian & G Performance 0.1
Local, portable Swift policy module. No dependency on G Alarm, AlarmKit, UIKit, network, storage or external libraries.
- Guardian: deterministic diagnostic precedence; never schedules, cancels, rewrites or repairs alarms. Verified means current observations match, not actual playback.
- Performance: gate optional work during foreground/critical activity and cap failure retry delays at one hour (15/30/60 min). No own timers or background work. Never use to throttle alarm scheduling, archive writes, recovery or required system checks.
- G Alarm uses pinned, byte-identical source copies, so runtime and build do not depend on network access or g-core availability. Sync only after explicit review and regression tests.
- Run `swift test --package-path Modules/GFoundation` twice, plus independent policy tests. G Alarm's existing critical CI is unchanged.
- No claims of actual battery improvement or physical-device readiness until measured. No publication or paid resources required.

Pinned source: a57e08817316d87cbb8eac474a68a7b992d5b1d0

## Guardian 2.0 — G Registry 1.5
- Pinned Guardian source and common policy tests: 095c97a0bb041e71bbb557426745a5b10603ad02. Performance source unchanged.
- Short-lived diagnostic and G Core read results: 5-second lifetime, monotonic clock and wall-time check, revision invalidation on system refresh and archive/mutation/response transitions. On foreground return, diagnostics re-read; stale results display a warning rather than a green status. No continuous polling; each visible observation gets a single cancellable expiry task.
- Permission is checked before, between and after observations; OS changes between observations are still possible. In-memory history holds at most 16 diagnostic issue transitions, deduplicated; no identifiers, titles, schedule times, storage or telemetry. Busy is not counted as a failure. No scheduling or cancellation changes. Actual alarm playback and lifecycle behavior require device QA.

## Performance 2.0 — G Registry 1.5
- Pinned Performance source and shared policy tests: 251f1a9241725ea6ebd67986f3737ad52ab37be7. Guardian source unchanged.
- Optional forecast and geocoder requests check foreground, alarm response/mutation, ringing and archive availability. Manual forecast refresh shares the same monotonic request budget as initial and automatic refresh; minimum 30 seconds between manual attempts for a city, 5/15 minutes for automatic requests, 15/30/60-minute automatic backoff after failures. A different city resets only the forecast budget; geocoding remains separately rate-limited even after forgetting a city. No network request is required by alarms.
- Permission/lifecycle is rechecked at request boundaries, with a generation token and bounded transfer checks. Do not penalize cancelled or obsolete requests. No city means no automatic timer; changing the city presence cannot suspend the first manual load. Existing privacy/transport limits remain. No claims of physical battery savings; calendar, voice and AI work are not newly throttled in this block. Required alarm validation remains unchanged.
