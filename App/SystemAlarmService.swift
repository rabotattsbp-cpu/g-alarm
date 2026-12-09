import AlarmKit
import ActivityKit
import SwiftUI
import Foundation

enum AlarmServiceError: LocalizedError {
    case denied, invalid, unconfirmed, activitiesDisabled, changedTime
    var errorDescription: String? { switch self { case .changedTime: "Время первого сигнала изменилось. Подтвердите команду заново."; case .denied: "Разрешите будильники G Alarm в настройках iPhone."; case .invalid: "Проверьте время и название будильника."; case .activitiesDisabled: "Для откладывания разрешите Live Activities или выключите откладывание."; case .unconfirmed: "Система не подтвердила новый сигнал. Проверьте список будильников." } }
}
@MainActor final class SystemAlarmService {
    private let manager = AlarmManager.shared
    var authorized: Bool { manager.authorizationState == .authorized }
    func authorize() async throws {
        if manager.authorizationState == .notDetermined { _ = try await manager.requestAuthorization() }
        guard manager.authorizationState == .authorized else { throw AlarmServiceError.denied }
    }
    func schedule(_ record: AlarmRecord, expectedFirstSignal: Date? = nil) async throws {
        guard record.valid else { throw AlarmServiceError.invalid }
        try await authorize()
        let days: [Locale.Weekday] = Weekday.ordered.filter { record.days.contains($0) }.map { day in
            switch day { case .monday: .monday; case .tuesday: .tuesday; case .wednesday: .wednesday; case .thursday: .thursday; case .friday: .friday; case .saturday: .saturday; case .sunday: .sunday }
        }
        let recurrence: Alarm.Schedule.Relative.Recurrence = days.isEmpty ? .never : .weekly(days)
        let schedule = Alarm.Schedule.relative(.init(time: .init(hour: record.hour, minute: record.minute), repeats: recurrence))
        if record.snooze != nil && !ActivityAuthorizationInfo().areActivitiesEnabled { throw AlarmServiceError.activitiesDisabled }
        let secondary: AlarmButton? = record.snooze.map { _ in .init(text: "Отложить", textColor: .white, systemImageName: "clock.arrow.circlepath") }
        let alert = AlarmPresentation.Alert(title: LocalizedStringResource(stringLiteral: record.label), stopButton: .init(text: "Выключить", textColor: .white, systemImageName: "stop.circle"), secondaryButton: secondary, secondaryButtonBehavior: record.snooze == nil ? nil : .countdown)
        let countdown: AlarmPresentation.Countdown? = record.snooze.map { _ in .init(title: "До повторного сигнала") }
        let attrs = AlarmAttributes(presentation: AlarmPresentation(alert: alert, countdown: countdown, paused: nil), metadata: GAlarmMetadata(label: record.label), tintColor: .blue)
        let duration = record.snooze.map { Alarm.CountdownDuration(preAlert: nil, postAlert: $0.seconds) }
        let config = AlarmManager.AlarmConfiguration<GAlarmMetadata>(countdownDuration: duration, schedule: schedule, attributes: attrs, stopIntent: nil, secondaryIntent: nil, sound: .default)
        if let expectedFirstSignal, record.nextOccurrence(after: Date()) != expectedFirstSignal { throw AlarmServiceError.changedTime }
        _ = try await manager.schedule(id: record.id, configuration: config)
    }
    func activeIDs() throws -> Set<UUID> { Set(try manager.alarms.map(\.id)) }
    func cancel(_ id: UUID) throws { if try activeIDs().contains(id) { try manager.cancel(id: id) } }
}
