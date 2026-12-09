import SwiftUI
import Foundation
import AlarmKit
import ActivityKit
import UIKit

@MainActor final class AlarmStore: ObservableObject {
    @Published private(set) var records: [AlarmRecord] = []
    @Published var error: String?
    @Published private(set) var ringing: AlarmRecord?
    @Published private(set) var responseBusy = false
    @Published private(set) var confirmedStopRevision = 0
    @Published private(set) var warning: String? = "Состояние будильников ещё не проверено."
    @Published private(set) var busy = false
    @Published private(set) var archiveBlocked = false
    @Published private(set) var diagnosticRevision: UInt64 = 0
    private(set) var guardianHistory = GGuardian.History()
    var canEdit: Bool { !busy && !archiveBlocked && !responseBusy && ringing == nil }
    private let service = SystemAlarmService()
    private let url: URL
    private let archiveMarker = "g.alarm.archive-established.v2"
    private var snapshot = AlarmSnapshot()
    private var persistedSnapshot: AlarmSnapshot?
    private var initialReadFailed = false
    private var syncGate = AlarmSyncGate()
    init() {
        url = URL.applicationSupportDirectory.appending(path: "GAlarm/alarms-v2.json")
        do {
            if let stored = try JournalDisk.loadIfPresent(from: url, requiringExisting: UserDefaults.standard.bool(forKey: archiveMarker)) {
                snapshot = stored; persistedSnapshot = stored
                UserDefaults.standard.set(true, forKey: archiveMarker)
            } else if let legacy = UserDefaults.standard.data(forKey: "g.alarm.records.v1") {
                let migrated = AlarmSnapshot(records: try AlarmArchive.decode(legacy))
                try JournalDisk.save(migrated, replacing: nil, to: url)
                snapshot = migrated; persistedSnapshot = migrated
                UserDefaults.standard.set(true, forKey: archiveMarker)
            }
            records = snapshot.records
        } catch { initialReadFailed = true; archiveBlocked = true; warning = "Архив не прочитан. Изменения заблокированы; данные не удалены." }
    }
    private func blockArchive(_ error: Error) {
        diagnosticRevision &+= 1
        archiveBlocked = true
        warning = "Состояние архива не подтверждено. Изменения заблокированы. \(error.localizedDescription)"
    }
    private func verifyArchive() throws {
        guard !archiveBlocked else { throw JournalError.archiveChanged }
        do { try JournalDisk.verify(expected: persistedSnapshot, at: url) }
        catch { blockArchive(error); throw error }
    }
    private func commit(_ next: AlarmSnapshot) throws {
        guard !archiveBlocked else { throw JournalError.archiveChanged }
        do {
            try JournalDisk.save(next, replacing: persistedSnapshot, to: url)
            persistedSnapshot = next; snapshot = next; records = next.records
            UserDefaults.standard.set(true, forKey: archiveMarker)
        } catch { blockArchive(error); throw error }
    }
    private func reconcile() throws {
        do { try reconcileVerified() }
        catch {
            if !archiveBlocked { warning = "Состояние будильников не подтверждено: \(error.localizedDescription)" }
            throw error
        }
    }
    private func reconcileVerified() throws {
        try verifyArchive()
        let outcome = try JournalRecovery.run(snapshot: snapshot, requireAuthorization: {
            guard service.authorized else { throw AlarmServiceError.denied }
        }, readActiveIDs: {
            try service.activeIDs()
        }, cancel: { id in
            try verifyArchive()
            try service.cancel(id)
        })
        if outcome.snapshot != snapshot { try commit(outcome.snapshot) }
        let unknown = outcome.unknownIDs
        warning = unknown.isEmpty ? nil : "Обнаружены системные сигналы вне архива (\(unknown.count)). Они не удалены автоматически."
    }
    private func refreshRinging() {
        guard service.authorized, let ids = try? service.alertingIDs() else { ringing = nil; return }
        ringing = snapshot.ringingRecord(alertingIDs: ids)
    }
    func respondToAlarm(_ id: UUID, snooze: Bool) {
        guard !responseBusy, !busy, ringing?.id == id, !snooze || ringing?.snooze != nil else { return }
        diagnosticRevision &+= 1
        responseBusy = true; defer { responseBusy = false; diagnosticRevision &+= 1 }
        do {
            try service.respond(id, snooze: snooze)
            if !snooze, let ids = try? service.alertingIDs(), ids.isEmpty { confirmedStopRevision += 1 }
            refresh()
        }
        catch { self.error = error.localizedDescription; refreshRinging() }
    }
    func refresh() {
        diagnosticRevision &+= 1
        guard !archiveBlocked else { refreshRinging(); return }
        guard syncGate.requestRefresh() else { return }
        do { try reconcile() } catch { /* reconcile has published the warning */ }
        refreshRinging()
    }
    private func beginMutation() -> Bool {
        guard canEdit, syncGate.beginMutation() else { return false }
        diagnosticRevision &+= 1
        busy = true
        return true
    }
    private func finishMutation() {
        // A pending journal may contain an unconfirmed system cancellation.
        // Leave it for a subsequent system event or foreground refresh, rather
        // than immediately repeating a side effect after an error.
        let refreshDeferred = syncGate.finishMutation(allowDeferredRefresh: snapshot.pending == nil)
        busy = false
        diagnosticRevision &+= 1
        if refreshDeferred { refresh() }
        else { refreshRinging() }
    }
    var canRetryInitialArchive: Bool { initialReadFailed && archiveBlocked && !busy && !responseBusy && persistedSnapshot == nil }
    func retryInitialArchive() -> Bool {
        guard canRetryInitialArchive, UIApplication.shared.isProtectedDataAvailable else { return false }
        diagnosticRevision &+= 1
        do {
            guard let recovered = try JournalDisk.loadIfPresent(from: url, requiringExisting: true) else { return false }
            try JournalDisk.verify(expected: recovered, at: url)
            snapshot = recovered; persistedSnapshot = recovered; records = recovered.records
            UserDefaults.standard.set(true, forKey: archiveMarker)
            initialReadFailed = false; archiveBlocked = false
            warning = "Архив прочитан. Системное расписание требует отдельной проверки."
            refreshRinging()
            return true
        } catch { blockArchive(error); return false }
    }
    func diagnose() -> AlarmDiagnostics {
        // Observations are intentionally read-only; never reconcile from diagnostics.
        let now = Date()
        let locked = busy || responseBusy
        var valid = !locked && !archiveBlocked && (try? JournalDisk.verify(expected: persistedSnapshot, at: url)) != nil
        var permitted = service.authorized
        var first: Set<UUID>?, second: Set<UUID>?
        if !locked && valid && permitted {
            first = try? service.activeIDs()
            permitted = permitted && service.authorized
            if permitted { second = try? service.activeIDs() }
            // Do not report a green snapshot if the disk changed during observations.
            valid = (try? JournalDisk.verify(expected: persistedSnapshot, at: url)) != nil
        }
        let report = AlarmDiagnostics.inspect(snapshot: snapshot, archiveOK: valid, busy: locked, authorized: permitted && service.authorized, first: first, second: second, activitiesEnabled: ActivityAuthorizationInfo().areActivitiesEnabled, now: now)
        guardianHistory.record(report.state)
        return report
    }
    func exportBackup() throws -> Data {
        guard !busy, !responseBusy, snapshot.pending == nil else { throw JournalError.invalidChange }
        try verifyArchive()
        return try GAlarmBackup.forExport(snapshot).encode()
    }
    func importBackup(_ backup: GAlarmBackup) throws -> Int {
        guard !responseBusy, ringing == nil, beginMutation() else { throw JournalError.invalidChange }
        defer { finishMutation() }
        try verifyArchive()
        let additions = try backup.additions(to: snapshot)
        if service.authorized {
            let active = try service.activeIDs()
            guard active.isDisjoint(with: Set(additions.map(\.id))) else { throw JournalError.systemStateChanged }
        }
        if !additions.isEmpty {
            try commit(AlarmSnapshot(records: snapshot.records + additions))
        }
        return additions.count
    }
    func monitor() async { for await _ in AlarmManager.shared.alarmUpdates { if Task.isCancelled { return }; refresh() } }
    func save(_ input: AlarmRecord, existing: Bool = false, expectedFirstSignal: Date? = nil, expectedOriginal: AlarmRecord? = nil, preflight: (() throws -> Void)? = nil) async -> Bool {
        guard beginMutation() else { return false }; defer { finishMutation() }
        do {
            guard input.valid else { throw AlarmServiceError.invalid }
            if input.enabled || snapshot.pending != nil { try await service.authorize() }
            if service.authorized {
                guard try service.alertingIDs().isEmpty else { throw AlarmServiceError.alarmRinging }
                try reconcile()
            }
            try Task.checkCancellation()
            try preflight?()
            if let expectedOriginal { try AlarmEditorSession.verifyOriginal(expectedOriginal, in: records) }
            if let expectedFirstSignal, input.nextOccurrence(after: Date()) != expectedFirstSignal { throw AlarmServiceError.changedTime }
            let mutation = try AlarmMutation.prepare(input: input, existing: existing, snapshot: snapshot)
            let old = mutation.old
            if old?.enabled == true && !service.authorized { throw AlarmServiceError.denied }
            if mutation.unchanged { return true }
            let candidate = mutation.candidate
            if service.authorized {
                guard try !service.activeIDs().contains(candidate.id) else { throw JournalError.systemStateChanged }
            }
            if !candidate.enabled && old?.enabled != true && !service.authorized {
                var next = records
                if let old { next.removeAll { $0.id == old.id } }
                next.append(candidate)
                try commit(AlarmSnapshot(records: next)); return true
            }
            let change = AlarmChange(oldID: old?.id, replacement: candidate)
            if candidate.enabled {
                var dispatched = false
                do {
                    try await service.schedule(candidate, expectedFirstSignal: expectedFirstSignal) {
                        // The journal is persisted immediately before the system call, only
                        // after preparation and the final synchronous validation succeeded.
                        try Task.checkCancellation()
                        try preflight?()
                        if let expectedFirstSignal, candidate.nextOccurrence(after: Date()) != expectedFirstSignal { throw AlarmServiceError.changedTime }
                        try commit(snapshot.beginning(change))
                        dispatched = true
                    }
                }
                catch {
                    // Before the dispatch boundary there is no scheduling side effect to recover.
                    guard dispatched else { throw error }
                    // Scheduling may have partially succeeded; reconcile once before returning.
                    // A reconciliation error itself must not trigger another cancellation attempt.
                    do {
                        try reconcile()
                        if mutation.confirmed(in: snapshot) { return true }
                    } catch {
                        if !archiveBlocked { warning = "Незавершённое изменение. Повторите проверку разрешений и состояния сигналов." }
                    }
                    throw error
                }
            } else {
                try commit(snapshot.beginning(change))
            }
            try reconcile()
            guard mutation.confirmed(in: snapshot) else { throw AlarmServiceError.unconfirmed }
            return true
        } catch {
            if !archiveBlocked, snapshot.pending != nil { warning = "Незавершённое изменение. Повторите проверку разрешений и состояния сигналов." }
            self.error = error.localizedDescription; return false
        }
    }
    func setEnabled(_ item: AlarmRecord, _ value: Bool) async { var edited = item; edited.enabled = value; _ = await save(edited, existing: true, expectedOriginal: item) }
    @discardableResult func remove(_ item: AlarmRecord, expectedOriginal: AlarmRecord? = nil) -> Bool {
        guard beginMutation() else { return false }; defer { finishMutation() }
        do {
            if service.authorized {
                guard try service.alertingIDs().isEmpty else { throw AlarmServiceError.alarmRinging }
                try reconcile()
            }
            guard snapshot.pending == nil else { throw JournalError.invalidChange }
            if let expectedOriginal { try AlarmEditorSession.verifyOriginal(expectedOriginal, in: records) }
            guard let current = records.first(where: { $0.id == item.id }) else { throw AlarmEditCommand.Failure.stale }
            guard !current.isProtectedFromDeletion else { self.error = "Сначала снимите защиту от удаления и сохраните будильник."; return false }
            if !service.authorized {
                guard !current.enabled else { throw AlarmServiceError.denied }
                try commit(AlarmSnapshot(records: records.filter { $0.id != item.id })); return true
            }
            try commit(snapshot.beginning(AlarmChange(oldID: item.id, replacement: nil))); try reconcile()
            guard snapshot.pending == nil, !records.contains(where: { $0.id == item.id }) else { throw AlarmServiceError.unconfirmed }
            return true
        } catch {
            if !archiveBlocked, snapshot.pending != nil { warning = "Удаление не подтверждено. Повторите проверку разрешений и состояния сигналов." }
            self.error = error.localizedDescription; return false
        }
    }
}
