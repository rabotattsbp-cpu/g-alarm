import SwiftUI

struct GCoreReadView: View {
    let result: GCoreReadResult
    var body: some View {
        switch result {
        case .unavailable(let state):
            Label(status(state), systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
        case .alarmSummary(let saved, let enabled, let next):
            LabeledContent("Всего", value: String(saved))
            LabeledContent("Включено", value: String(enabled))
            if let next { LabeledContent("Ближайший по расписанию") { Text(next.date, format: .dateTime.weekday(.abbreviated).hour().minute()) } }
            else { Text("Нет включённых будильников") }
            Text("Активное откладывание не учитывается.").font(.caption)
        case .sleep(let plan):
            if let plan {
                LabeledContent("Начать подготовку") { Text(plan.bedtime, format: .dateTime.weekday(.abbreviated).hour().minute()) }
                LabeledContent("Подъём") { Text(plan.wake, format: .dateTime.weekday(.abbreviated).hour().minute()) }
                let available = plan.minutesAvailable(after: .now)
                Text("Доступно около \(available / 60) ч \(available % 60) мин сна с учётом подготовки.")
            } else { Text("Нет ближайшего сигнала для расчёта или настройки сна недопустимы.") }
            Text("Это планирование, не измерение сна.").font(.caption)
        case .diagnostics(let report):
            Label(status(report.state), systemImage: report.consistent ? "checkmark.shield" : "exclamationmark.shield")
            if let count = report.missing { LabeledContent("Отсутствуют", value: String(count)) }
            if let count = report.unexpected { LabeledContent("Неизвестные", value: String(count)) }
            if let count = report.disabledButScheduled { LabeledContent("Выключены, но запланированы", value: String(count)) }
            if report.countdownUnavailable { Text("Live Activities отключены для настроенных отсчётов.").foregroundStyle(.orange) }
            Text("Совпадение списка не подтверждает фактическое срабатывание звука.").font(.caption)
        }
    }
    private func status(_ state: AlarmDiagnostics.State) -> String {
        switch state {
        case .verified: "Системный список совпадает"
        case .busy: "Выполняется операция"
        case .archiveUnavailable: "Архив не подтверждён"
        case .permissionMissing: "Нет разрешения AlarmKit"
        case .systemUnavailable: "Система недоступна"
        case .unstable: "Требуется повторная проверка"
        case .pendingChange: "Незавершённое изменение"
        case .mismatch: "Обнаружено расхождение"
        }
    }
}
