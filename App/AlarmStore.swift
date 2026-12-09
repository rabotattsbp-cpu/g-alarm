import SwiftUI
import Foundation
import AlarmKit

@MainActor final class AlarmStore: ObservableObject {
    @Published private(set) var records: [AlarmRecord] = []
    @Published var error: String?
    @Published private(set) var warning: String?
    @Published private(set) var busy = false
    @Published private(set) var archiveBlocked = false
    var canEdit: Bool { !busy && !archiveBlocked }
    private let service = SystemAlarmService()
    private let url: URL
    private var snapshot = AlarmSnapshot()
    init() {
        url = URL.applicationSupportDirectory.appending(path: "GAlarm/alarms-v2.json")
        do {
            if FileManager.default.fileExists(atPath: url.path) { snapshot = try JournalDisk.load(from: url) }
            else if let legacy = UserDefaults.standard.data(forKey: "g.alarm.records.v1") {
                snapshot = AlarmSnapshot(records: try AlarmArchive.decode(legacy)); try JournalDisk.save(snapshot, to: url)
            }
            records = snapshot.records
        } catch { archiveBlocked = true; warning = "Архив не прочитан. Изменения заблокированы; данные не удалены." }
    }
    private func commit(_ next: AlarmSnapshot) throws {
        try JournalDisk.save(next, to: url); snapshot = next; records = next.records
    }
    private func reconcile() throws {
        guard service.authorized else { warning = "Нет разрешения на будильники. Состояние сигналов не подтверждено."; return }
        let ids = try service.activeIDs()
        let plan = try snapshot.recovery(activeIDs: ids)
        if let id = plan.cancel { try service.cancel(id) }
        if plan.result != snapshot { try commit(plan.result) }
        let unknown = snapshot.unknownIDs(activeIDs: try service.activeIDs())
        warning = unknown.isEmpty ? nil : "Обнаружены системные сигналы вне архива (\(unknown.count)). Они не удалены автоматически."
    }
    func refresh() {
        guard !busy, !archiveBlocked else { return }
        do { try reconcile() } catch { warning = "Состояние будильников не подтверждено: \(error.localizedDescription)" }
    }
    func monitor() async { for await _ in AlarmManager.shared.alarmUpdates { if Task.isCancelled { return }; refresh() } }
    func save(_ input: AlarmRecord, existing: Bool = false, expectedFirstSignal: Date? = nil) async -> Bool {
        guard canEdit else { return false }; busy = true; defer { busy = false }
        do {
            guard input.valid else { throw AlarmServiceError.invalid }
            if input.enabled || snapshot.pending != nil { try await service.authorize() }
            if service.authorized { try reconcile() }
            if let expectedFirstSignal, input.nextOccurrence(after: Date()) != expectedFirstSignal { throw AlarmServiceError.changedTime }
            guard snapshot.pending == nil else { throw JournalError.invalidChange }
            let old = records.first { $0.id == input.id }
            if existing && old == nil { throw AlarmServiceError.unconfirmed }
            if old?.enabled == true && !service.authorized { throw AlarmServiceError.denied }
            var candidate = input; if old != nil { candidate.id = UUID() }
            if !candidate.enabled && old?.enabled != true && !service.authorized {
                var next = records.filter { $0.id != input.id }; next.append(candidate)
                try commit(AlarmSnapshot(records: next)); return true
            }
            try commit(snapshot.beginning(AlarmChange(oldID: old?.id, replacement: candidate)))
            if candidate.enabled { try await service.schedule(candidate, expectedFirstSignal: expectedFirstSignal) }
            try reconcile()
            guard records.contains(where: { $0.id == candidate.id && $0.enabled == candidate.enabled }) else { throw AlarmServiceError.unconfirmed }
            return true
        } catch {
            if snapshot.pending != nil { do { try reconcile() } catch { warning = "Незавершённое изменение. Повторите проверку разрешений и состояния сигналов." } }
            self.error = error.localizedDescription; return false
        }
    }
    func setEnabled(_ item: AlarmRecord, _ value: Bool) async { var edited = item; edited.enabled = value; _ = await save(edited, existing: true) }
    func remove(_ item: AlarmRecord) {
        guard canEdit else { return }; busy = true; defer { busy = false }
        do {
            if service.authorized { try reconcile() }
            guard snapshot.pending == nil else { throw JournalError.invalidChange }
            guard records.contains(where: { $0.id == item.id }) else { return }
            if !service.authorized {
                guard !item.enabled else { throw AlarmServiceError.denied }
                try commit(AlarmSnapshot(records: records.filter { $0.id != item.id })); return
            }
            try commit(snapshot.beginning(AlarmChange(oldID: item.id, replacement: nil))); try reconcile()
        } catch { self.error = error.localizedDescription }
    }
}
