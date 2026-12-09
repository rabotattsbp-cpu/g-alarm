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
