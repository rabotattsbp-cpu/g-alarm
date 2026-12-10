import SwiftUI
import UIKit

struct GDiagnosticsView: View {
    @ObservedObject var store: AlarmStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @State private var report: AlarmDiagnostics?
    @State private var stamp: GGuardian.ObservationStamp?
    @State private var missingIcons: [String]?
    @State private var recoveryMessage: String?
    var body: some View {
        NavigationStack {
            List {
                if let report, let stamp, phase == .active,
                   stamp.isCurrent(revision: store.diagnosticRevision, uptime: ProcessInfo.processInfo.systemUptime, date: Date()) {
                    Section {
                        Label(title(report.state), systemImage: report.consistent ? "checkmark.shield" : "exclamationmark.shield")
                            .foregroundStyle(report.consistent ? Color.green : Color.orange)
                        Text("Проверено: " + report.checkedAt.formatted(date: .omitted, time: .standard)).font(.caption)
                        LabeledContent("Сохранено", value: String(report.saved))
                        LabeledContent("Включено", value: String(report.enabled))
                        LabeledContent("Отсутствуют в системе", value: report.missing.map { String($0) } ?? "Не проверено")
                        LabeledContent("Неизвестные системные сигналы", value: report.unexpected.map { String($0) } ?? "Не проверено")
                        LabeledContent("Выключены, но есть в системе", value: report.disabledButScheduled.map { String($0) } ?? "Не проверено")
                        if report.countdownUnavailable { Text("Для настроенных отсчётов отключены Live Activities.").foregroundStyle(.orange) }
                    }
                    Section("Иконки") {
                        if let missingIcons {
                            LabeledContent("Проверено системных символов", value: String(GIconCatalog.names.count))
                            Text(missingIcons.isEmpty ? "Все доступны на этом устройстве" : "Недоступны: " + missingIcons.joined(separator: ", ")).foregroundStyle(missingIcons.isEmpty ? Color.secondary : Color.orange)
                        }
                    }
                    Section("Важно") {
                        Text("Диагностика сверяет локальный архив и системные идентификаторы. Она не доказывает, что звук сработает в нужный момент. Нужен тест на iPhone.")
                        Text("Никакие будильники не изменяются и не удаляются.")
                    }
                }
                if report != nil && (phase != .active || stamp?.isCurrent(revision: store.diagnosticRevision, uptime: ProcessInfo.processInfo.systemUptime, date: Date()) != true) {
                    Section {
                        Label("Результат устарел. Проверьте заново.", systemImage: "exclamationmark.shield").foregroundStyle(.orange)
                        Text("Предыдущий результат не подтверждает текущее состояние.").font(.caption)
                    }
                }
                if !store.guardianHistory.issues.isEmpty {
                    Section("История проблем текущего сеанса") {
                        Text(store.guardianHistory.issues.map { title($0) }.joined(separator: "\n"))
                            .font(.caption)
                        Text("До 16 изменений состояния; без имён, времени сигналов и идентификаторов. Не сохраняется после закрытия процесса.").font(.caption).foregroundStyle(.secondary)
                    }
                }
                Section {
                    Button("Проверить заново") { check() }
                    if store.canRetryInitialArchive {
                        Button("Повторить чтение архива") {
                            recoveryMessage = store.retryInitialArchive() ? "Архив прочитан. Системные сигналы не изменялись." : "Архив не удалось прочитать. Исходный файл сохранён."
                            check()
                        }
                    }
                    if let recoveryMessage { Text(recoveryMessage).font(.caption) }
                    Button("Открыть настройки iPhone") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                    }
                }
                Section("Сборка") {
                    LabeledContent("Версия", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—")
                    LabeledContent("Номер сборки", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "—")
                    Text("Готовность к выпуску подтверждается отдельными испытаниями на физическом iPhone. Диагностика не заменяет их.").font(.caption)
                }
            }.navigationTitle("Диагностика")
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Закрыть") { dismiss() } } }
                .onAppear { check() }
                .onChange(of: phase) { _, value in if value == .active { check() } else { stamp = nil } }
                .onChange(of: store.diagnosticRevision) { _, value in if stamp?.revision != value { stamp = nil } }
                .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in stamp = nil }
                .task(id: stamp) {
                    guard let observed = stamp else { return }
                    do { try await Task.sleep(for: .seconds(observed.remaining(at: ProcessInfo.processInfo.systemUptime))) } catch { return }
                    guard !Task.isCancelled, stamp == observed else { return }
                    stamp = nil
                }
        }
    }
    private func check() {
        guard phase == .active else { stamp = nil; return }
        let uptime = ProcessInfo.processInfo.systemUptime
        let observation = store.diagnose()
        report = observation
        stamp = GGuardian.ObservationStamp(revision: store.diagnosticRevision, uptime: uptime, checkedAt: observation.checkedAt)
        if missingIcons == nil { missingIcons = GIconCatalog.names.filter { UIImage(systemName: $0) == nil } }
    }
    private func title(_ state: AlarmDiagnostics.State) -> String {
        switch state {
        case .verified: "Список сигналов совпадает"
        case .busy: "Дождитесь завершения операции"
        case .archiveUnavailable: "Архив не подтверждён"
        case .permissionMissing: "Нет разрешения AlarmKit"
        case .systemUnavailable: "Система не ответила"
        case .unstable: "Системный список изменился"
        case .pendingChange: "Есть незавершённое изменение"
        case .mismatch: "Обнаружено расхождение"
        }
    }
}

struct GSleepView: View {
    @ObservedObject var store: AlarmStore
    @Environment(\.dismiss) private var dismiss
    @AppStorage("g.sleep.minutes") private var minutes = 480
    @AppStorage("g.sleep.preparation") private var preparation = 15
    var body: some View {
        NavigationStack {
            Form {
                Section("План сна") {
                    Stepper("Сон: \(minutes / 60) ч \(minutes % 60) мин", value: $minutes, in: 240...720, step: 15)
                    Stepper("Подготовка: \(preparation) мин", value: $preparation, in: 0...60, step: 5)
                }
                TimelineView(.periodic(from: .now, by: 60)) { context in
                    let confirmed = store.warning == nil && !store.archiveBlocked && !store.busy && store.ringing == nil
                    let assessment = confirmed ? GIntelligence.assess(records: store.records, sleepMinutes: minutes,
                                                                     preparationMinutes: preparation, now: context.date) : nil
                    let plan = assessment?.plan
                    Section("По ближайшему расписанию") {
                        if !confirmed {
                            Text("Состояние будильников не подтверждено.")
                        } else if assessment == nil {
                            Text("Расчёт недоступен. Проверьте расписание и настройки.")
                        } else if let plan {
                            LabeledContent("Начать подготовку") { Text(plan.bedtime, format: .dateTime.weekday(.abbreviated).hour().minute()) }
                            LabeledContent("Выключить свет") { Text(plan.lightsOut, format: .dateTime.weekday(.abbreviated).hour().minute()) }
                            LabeledContent("Подъём") { Text(plan.wake, format: .dateTime.weekday(.abbreviated).hour().minute()) }
                            if plan.bedtime < context.date {
                                let available = plan.minutesAvailable(after: context.date)
                                Text("До сигнала доступно около \(available / 60) ч \(available % 60) мин сна с учётом подготовки.").foregroundStyle(.orange)
                            }
                        } else { Text("Нет доступного ближайшего будильника.") }
                    }
                    if let assessment {
                        let week = assessment.week
                        Section("Ближайшие 7 дней") {
                            ForEach(week.days) { day in
                                LabeledContent {
                                    if let wake = day.wake {
                                        Text(wake, format: .dateTime.hour().minute()).monospacedDigit()
                                        if day.alarmCount > 1 { Text(" · \(day.alarmCount) сигн.").font(.caption).foregroundStyle(.secondary) }
                                    } else { Text("Нет сигнала").foregroundStyle(.secondary) }
                                } label: { Text(day.date, format: .dateTime.weekday(.wide).day().month(.abbreviated)) }
                            }
                        }
                        Section("G Intelligence") {
                            ForEach(Array(assessment.hints.enumerated()), id: \.offset) { _, hint in
                                switch hint {
                                case .noAlarm: Text("Нет ближайшего сигнала для расчёта.")
                                case .timeShort(let missing): Text("До выбранной продолжительности сна не хватает \(missing / 60) ч \(missing % 60) мин.").foregroundStyle(.orange)
                                case .multipleAlarms(let days): Text("В \(days) дн. из ближайших семи есть несколько сигналов. Проверьте расписание.")
                                case .planned: Text("До ближайшего сигнала достаточно времени для выбранного плана.")
                                }
                            }
                            Text("Подсказки основаны только на текущем расписании и настройках. Ничего не меняют автоматически.").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                Section { Text("Планирование, а не измерение сна. Расчёт не изменяет сигналы, не учитывает активное откладывание и не использует медицинские данные.").font(.caption) }
            }.navigationTitle("G Sleep")
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Закрыть") { dismiss() } } }
        }
    }
}
