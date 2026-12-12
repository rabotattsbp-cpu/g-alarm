# G Ecosystem — local contract v1

G Alarm is the first consumer. Calendar, Tasks and Notes are future separate consumers, not installed applications.
The Swift core is independent of SwiftUI, AlarmKit and network. GCoreReadRequest uses version/module/query;
supported modules are alarm, sleep and system. Unknown versions, mismatched module/query pairs and unsupported
phrases are rejected. The read engine receives an explicit fresh diagnostic snapshot and returns typed data.
It never requests permission, changes schedules, accesses external apps or stores conversation history.
GCoreRequest v1 remains the separate draft-only alarm mutation boundary. A user confirmation and system
validation are still required for scheduling. Future app integrations must use their own explicit permissions
and schemas. No app-group entitlement, cloud sync, credential sharing or cross-app execution is enabled.

## Draft refinement
GCoreDraftContext is ephemeral, limited to five minutes, and applies exclusively to a new unsaved alarm. It produces a canonical full command, not a system action. The user must verify and confirm the revised command. No long-term dialogue history is stored.

## Shared design and motion
Shared/GDesign.swift is consumed by the application and widget extension. GMotion in GAlarmCore provides pure gesture decisions and shared durations for future applications. Rendering, actual touch behavior and energy use remain device QA requirements.

## Audio and sleep planning
G Audio adds deterministic original waveforms and a bounded one-tone cache. GSleepWeek and GIntelligence are pure read-only models with explicit local inputs. They do not measure actual sleep or store behavioral history.

## G Sync profile v1
GProfile is a bounded, versioned, validated portable settings file. Only explicit export and import with a preview and stale preference check are implemented. It is not cloud sync or an App Group entitlement. G Calendar accepts separate user-chosen preparation and travel estimates, never computes routes.

## Shared schedule projection
GScheduleProjection centralizes next, per-day and seven-day calculations without scheduling side effects. The weekly path advances each record by occurrences, skips unused days and handles one-shots once. G Sleep uses one timeline. Release preflight is intentionally distinct from device verification.

## G Intelligence 2.0 — local verified advisory snapshot and model proposal guard
- Existing G Sleep view now uses one validated read-only assessment for plan, week and hints. Distinguishes unavailable observations from no enabled alarm; invalid preferences, aliases and unprojectable records fail closed. No health data, history, learning, scheduling or network. Existing layout and confirmation boundary remain.
- Local model proposals reject oversized, multiline or control-character input/output before trimming. If the deterministic parser understands the original intent, the model must preserve it exactly. Unrecognized input still yields only a manually reviewed suggestion, not proof of intent. Requests are cancelled or discarded on lifecycle, alarm state/revision, time or command changes; no permission or scheduling authority added. Actual FoundationModels availability and behavior require device QA.

### Intelligence follow-up: consistent raw command and review boundary
- All direct command routes (creation, edits, reads and draft refinement) share raw text validation before whitespace normalization. Reject line separators/control characters, preserving existing length limits and explicit confirmation. No supported command grammar removed other than unsafe raw separators.
- Proposal acceptance rechecks the exact source, request identity, store revision, and a five-minute wall/monotonic review lifetime; starting dictation invalidates the proposal. The lifetime is checked at acceptance, not a promise of timer-driven visual disappearance. The output remains a suggestion and requires separate deterministic preparation and user confirmation. Unknown source intent is still not proven by a model.
- Read-only sleep command uses the same validated assessment as G Sleep; invalid preferences return unavailable rather than a misleading empty plan. Existing diagnostics freshness gate preserved. No new APIs, persistence, permissions, payment or automatic scheduling.

## G Bridge 1.0 — G Alarm local read-only boundary
- GBridge.Request v1 specifies destination GAlarm, operation read, and one of three typed queries (alarmSummary, sleepPlan, diagnostics). Bounded JSON envelope (1024 bytes), explicit field allowlist, validation on encode, decode and execution. This is a local contract, not authentication, a network endpoint, or permission to schedule. Existing read engine remains the sole authority for freshness, diagnostic consistency and local schedule estimates.
- iOS App Intent OpenGBridge with typed section and shortcut “Сводка G” queues only a fixed read-only phrase. The app opens for local review. Existing command inbox/presentation guards prevent overriding an open editor or ringing screen; a queued request is not proof of presentation. No alarm data is returned to Shortcuts. No microphone, calendar or alarm permission is requested by the bridge. No changes to other G apps, App Groups, transport, cloud, background polling, shared credentials or mutation capabilities. Cross-app data exchange is not implemented and would require separate authorization and contract review.
- G Alarm's local read UI routes through the validated bridge adapter. Its GCoreReadResult is an internal display result, not a public wire response. Existing confirmation path for mutations is unchanged. Actual shortcut discovery and invocation require physical device verification.

### G Bridge 1.0 follow-up — typed handoff and dedicated read-only sheet
The bridge now uses a typed, in-memory handoff instead of converting the request into command text. A 30-second wall/monotonic admission window prevents delayed launches; the inbox consumes the request once and clears expired bridge entries before admission. This window limits local queued launches, not caller authentication or wire replay. Existing HomeView presentation guard still takes precedence; blocked requests may be discarded, not silently retried. The dedicated GBridgeSheet exposes only the typed read, refresh and close actions; no editable command, microphone, AI, mutation confirmation or external data return. A fresh diagnostic snapshot and the existing five-second observation lifetime are used, with invalidation on scene, revision, edit-gate and significant-time changes. Refresh is manual. Existing CommandSheet remains separate and unchanged in its mutation authority. Corrected missing list.bullet catalog entry; actual shortcut appearance and invocation still require iPhone QA.

## G Release Control 1.0
Cloud gate joins required jobs and independently validates same-run unsigned build and simulator artifacts, records exact revision, versions, architecture and SHA-256 evidence, and creates a checksum-protected unsigned candidate with tracked sources. It never signs, grants permissions, publishes or approves a release. Physical device QA and user approval remain blocking. No production app changes.
