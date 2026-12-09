import AlarmKit
import ActivityKit
import SwiftUI
import Foundation

enum AlarmServiceError: LocalizedError {
    case denied, invalid, unconfirmed, activitiesDisabled, changedTime, alarmRinging
    var errorDescription: String? { switch self { case .alarmRinging: "Сначала остановите активный сигнал."; case .changedTime: "Время первого сигнала изменилось. Подтвердите команду заново."; case .denied: "Разрешите будильники G Alarm в настройках iPhone."; case .invalid: "Проверьте время и название будильника."; case .activitiesDisabled: "Для отсчёта в Dynamic Island или откладывания разрешите Live Activities либо выключите эти функции."; case .unconfirmed: "Система не подтвердила новый сигнал. Проверьте список будильников." } }
}
@MainActor final class SystemAlarmService {
    private let manager = AlarmManager.shared
    var authorized: Bool { manager.authorizationState == .authorized }
    func authorize() async throws {
        if manager.authorizationState == .notDetermined { _ = try await manager.requestAuthorization() }
        guard manager.authorizationState == .authorized else { throw AlarmServiceError.denied }
    }
    func schedule(_ record: AlarmRecord, expectedFirstSignal: Date? = nil, beforeDispatch: () throws -> Void) async throws {
        guard record.valid else { throw AlarmServiceError.invalid }
        // Permission must have been requested before this transaction boundary.
        guard authorized else { throw AlarmServiceError.denied }
        let days: [Locale.Weekday] = Weekday.ordered.filter { record.days.contains($0) }.map { day in
            switch day { case .monday: .monday; case .tuesday: .tuesday; case .wednesday: .wednesday; case .thursday: .thursday; case .friday: .friday; case .saturday: .saturday; case .sunday: .sunday }
        }
        let recurrence: Alarm.Schedule.Relative.Recurrence = days.isEmpty ? .never : .weekly(days)
        let schedule = Alarm.Schedule.relative(.init(time: .init(hour: record.hour, minute: record.minute), repeats: recurrence))
        let countdownPolicy = AlarmCountdownPolicy(record: record)
        if countdownPolicy.needsLiveActivity && !ActivityAuthorizationInfo().areActivitiesEnabled { throw AlarmServiceError.activitiesDisabled }
        let secondary: AlarmButton? = record.snooze.map { _ in .init(text: "Отложить", textColor: .white, systemImageName: "clock.arrow.circlepath") }
        let alert = AlarmPresentation.Alert(title: LocalizedStringResource(stringLiteral: record.label), stopButton: .init(text: "Выключить", textColor: .white, systemImageName: "stop.circle"), secondaryButton: secondary, secondaryButtonBehavior: record.snooze == nil ? nil : .countdown)
        let countdown: AlarmPresentation.Countdown? = countdownPolicy.needsLiveActivity ? .init(title: "До сигнала", pauseButton: nil) : nil
        let attrs = AlarmAttributes(presentation: AlarmPresentation(alert: alert, countdown: countdown, paused: nil), metadata: GAlarmMetadata(label: record.label), tintColor: .blue)
        let duration: Alarm.CountdownDuration? = countdownPolicy.needsLiveActivity ? .init(preAlert: countdownPolicy.preAlert, postAlert: countdownPolicy.postAlert) : nil
        if let tone = record.tone { try TonePreview.prepare(tone) }
        let config = AlarmManager.AlarmConfiguration<GAlarmMetadata>(countdownDuration: duration, schedule: schedule, attributes: attrs, stopIntent: nil, secondaryIntent: nil, sound: record.tone.map { .named($0.filename) } ?? .default)
        if let expectedFirstSignal, record.nextOccurrence(after: Date()) != expectedFirstSignal { throw AlarmServiceError.changedTime }
        guard try alertingIDs().isEmpty else { throw AlarmServiceError.alarmRinging }
        try Task.checkCancellation()
        guard try !activeIDs().contains(record.id) else { throw AlarmServiceError.unconfirmed }
        try beforeDispatch()
        _ = try await manager.schedule(id: record.id, configuration: config)
    }
    func alertingIDs() throws -> Set<UUID> { Set(try manager.alarms.filter { $0.state == .alerting }.map(\.id)) }
    func respond(_ id: UUID, snooze: Bool) throws {
        guard authorized, try alertingIDs().contains(id) else { throw AlarmServiceError.unconfirmed }
        if snooze { try manager.countdown(id: id) } else { try manager.stop(id: id) }
    }
    func activeIDs() throws -> Set<UUID> { Set(try manager.alarms.map(\.id)) }
    func cancel(_ id: UUID) throws {
        // Recovery may run from a system update while an old signal is ringing.
        // Do not silence it implicitly as part of replacing or deleting its record.
        guard try !alertingIDs().contains(id) else { throw AlarmServiceError.alarmRinging }
        if try activeIDs().contains(id) { try manager.cancel(id: id) }
    }
}
