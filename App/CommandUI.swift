import SwiftUI
import AppIntents
import AVFoundation
import UIKit

@MainActor final class CommandRouter: ObservableObject {
    static let shared = CommandRouter()
    struct Request: Identifiable {
        enum Payload { case command(String), bridge(GBridge.Handoff) }
        let id = UUID()
        let payload: Payload
    }
    // Inbox only. HomeView owns actual presentation and never replaces an open editor.
    @Published private(set) var incoming: Request?
    func open(_ text: String = "") {
        guard GAlarmRoute.acceptsCommand(text) else { return }
        discardExpiredBridge()
        guard incoming == nil else { return }
        incoming = Request(payload: .command(text))
    }
    /// Typed read-only handoff, never text or a mutation draft.
    func openBridge(_ request: GBridge.Request) throws {
        discardExpiredBridge()
        guard incoming == nil else { throw GBridge.Failure.inboxBusy }
        let handoff = try GBridge.Handoff(request: request, createdAt: Date(),
                                          uptime: ProcessInfo.processInfo.systemUptime)
        incoming = Request(payload: .bridge(handoff))
    }
    private func discardExpiredBridge() {
        if let incoming, case .bridge(let handoff) = incoming.payload,
           !handoff.isCurrent(now: Date(), uptime: ProcessInfo.processInfo.systemUptime) {
            self.incoming = nil
        }
    }
    func take() -> Request? {
        discardExpiredBridge()
        let request = incoming; incoming = nil; return request
    }
}
struct OpenAlarmCommand: AppIntent {
    static var title: LocalizedStringResource = "Подготовить будильник"
    static var description = IntentDescription("Открывает G Alarm для проверки и подтверждения команды.")
    static var openAppWhenRun = true
    @Parameter(title: "Команда") var command: String
    @MainActor func perform() async throws -> some IntentResult {
        CommandRouter.shared.open(command)
        return .result()
    }
}
struct OpenGVoiceCommand: AppIntent {
    static var title: LocalizedStringResource = "Открыть команду G"
    static var description = IntentDescription("Открывает голосовой ввод. Микрофон включается только по нажатию.")
    static var openAppWhenRun = true
    @MainActor func perform() async throws -> some IntentResult {
        CommandRouter.shared.open()
        return .result()
    }
}
enum GBridgeSection: String, AppEnum {
    case alarmSummary, sleepPlan, diagnostics
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Раздел G Alarm"
    static var caseDisplayRepresentations: [Self: DisplayRepresentation] = [
        .alarmSummary: "Будильники", .sleepPlan: "План сна", .diagnostics: "Диагностика"
    ]
    var query: GCoreReadRequest.Query {
        switch self {
        case .alarmSummary: .alarmSummary
        case .sleepPlan: .sleepPlan
        case .diagnostics: .diagnostics
        }
    }
}
struct OpenGBridge: AppIntent {
    static var title: LocalizedStringResource = "Открыть сводку G Alarm"
    static var description = IntentDescription("Открывает локальный раздел чтения. Не возвращает расписание в Команды и не меняет сигналы.")
    static var openAppWhenRun = true
    @Parameter(title: "Раздел") var section: GBridgeSection
    @MainActor func perform() async throws -> some IntentResult {
        try CommandRouter.shared.openBridge(.init(query: section.query))
        return .result()
    }
}
struct GAlarmShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: OpenAlarmCommand(), phrases: ["Будильник в \(.applicationName)", "Set an alarm in \(.applicationName)"], shortTitle: "Будильник", systemImageName: "alarm")
        AppShortcut(intent: OpenGVoiceCommand(), phrases: ["Команда в \(.applicationName)", "Open command in \(.applicationName)"], shortTitle: "Команда G", systemImageName: "mic")
        AppShortcut(intent: OpenGBridge(), phrases: ["Сводка в \(.applicationName)", "Open overview in \(.applicationName)"], shortTitle: "Сводка G", systemImageName: "list.bullet")
    }
}
/// External read requests have no text field, microphone, AI or confirmation
/// action. All results stay inside the app and use a fresh local observation.
struct GBridgeSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @ObservedObject var store: AlarmStore
    let handoff: GBridge.Handoff
    @State private var result: GCoreReadResult?
    @State private var stamp: GGuardian.ObservationStamp?
    @State private var message: String?
    @State private var admitted = false

    var body: some View {
        NavigationStack {
            Form {
                Section(handoff.request.query.title) {
                    if let result, let stamp, phase == .active,
                       stamp.isCurrent(revision: store.diagnosticRevision,
                                       uptime: ProcessInfo.processInfo.systemUptime, date: Date()) {
                        GCoreReadView(result: result)
                    } else {
                        Text(message ?? "Ответ устарел. Обновите его.").foregroundStyle(.secondary)
                    }
                    Button("Обновить ответ") { refresh() }
                        .disabled(!admitted || phase != .active || !store.canEdit)
                    Text("Только чтение. Данные не передаются в Команды.").font(.caption).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Сводка G")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Закрыть") { dismiss() } } }
            .onAppear {
                guard !admitted else { return }
                guard handoff.isCurrent(now: Date(), uptime: ProcessInfo.processInfo.systemUptime) else {
                    message = "Запрос устарел. Запустите Сводку G заново."; return
                }
                admitted = true
                refresh()
            }
            .onChange(of: phase) { _, value in if value != .active { invalidate() } }
            .onChange(of: store.diagnosticRevision) { _, value in
                if stamp?.revision != value { invalidate() }
            }
            .onChange(of: store.canEdit) { _, value in if !value { invalidate() } }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in invalidate() }
            .task(id: stamp) {
                guard let observed = stamp else { return }
                do { try await Task.sleep(for: .seconds(observed.remaining(at: ProcessInfo.processInfo.systemUptime))) } catch { return }
                guard !Task.isCancelled, stamp == observed else { return }
                invalidate()
            }
        }
    }
    private func invalidate() { stamp = nil; result = nil }
    private func refresh() {
        invalidate(); message = nil
        guard admitted, phase == .active, store.canEdit else {
            message = "Состояние недоступно. Обновите после завершения операции."; return
        }
        let uptime = ProcessInfo.processInfo.systemUptime
        let observation = store.diagnose()
        let profile = GPreferences.profile
        do {
            result = try GBridge.read(handoff.request, records: store.records, diagnostics: observation,
                                      sleepMinutes: profile.sleepMinutes, preparationMinutes: profile.sleepPreparation,
                                      now: Date())
            stamp = GGuardian.ObservationStamp(revision: store.diagnosticRevision, uptime: uptime,
                                               checkedAt: observation.checkedAt)
        } catch { invalidate(); message = "Не удалось получить подтверждённую сводку." }
    }
}
struct CommandSheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var store: AlarmStore
    @State var input: String
    @State private var message: String?
    @State private var preview: AlarmRecord?
    @State private var preparedInput: String?
    @State private var expected: Date?
    @State private var busy = false
    @State private var draftID = UUID()
    @State private var draftContext: GCoreDraftContext?
    @State private var followup = ""
    @State private var queryUpcoming = false
    @State private var readQuery: GCoreReadRequest?
    @State private var readResult: GCoreReadResult?
    @State private var readAt: Date?
    @State private var readStamp: GGuardian.ObservationStamp?
    @State private var original: AlarmRecord?
    @State private var aiProposal: GAIProposal.Review?
    @State private var aiBusy = false
    @State private var aiTask: Task<Void, Never>?
    @State private var aiRevision = UUID()
    @StateObject private var speech = GSpeechInput()
    @Environment(\.scenePhase) private var phase
    var body: some View {
        NavigationStack {
            Form {
                Section("Команда") {
                    TextField("Будильник на 07:30 по будням", text: $input, axis: .vertical).onChange(of: input) { _,_ in preview = nil; expected = nil; original = nil; message = nil; queryUpcoming = false; readQuery = nil; readResult = nil; readAt = nil; readStamp = nil; draftID = UUID(); draftContext = nil; followup = ""; cancelAI() }.disabled(busy)
                    Text("Можно диктовать: «Джи, разбуди меня в семь тридцать по будням» или «Когда следующий будильник?». Установка только после подтверждения.").font(.caption).foregroundStyle(.secondary)
                    Button {
                        cancelAI()
                        if speech.listening { speech.stop() }
                        else {
                            // A new voice request must not inherit an older prepared alarm.
                            input = ""; preview = nil; expected = nil; original = nil
                            preparedInput = nil; draftContext = nil; followup = ""; draftID = UUID()
                            queryUpcoming = false; readQuery = nil; readResult = nil; readAt = nil; readStamp = nil
                            message = nil
                            Task { await speech.start() }
                        }
                    } label: {
                        Label(speech.listening ? "Остановить запись" : "Сказать команду", systemImage: speech.listening ? "stop.circle.fill" : "mic.fill")
                    }.disabled(busy || speech.requesting || store.ringing != nil)
                    if let error = speech.error { Text(error).font(.caption).foregroundStyle(.secondary) }
                    Text("Распознавание только на устройстве, если русский язык поддерживается iPhone. Микрофон включается по кнопке.").font(.caption).foregroundStyle(.secondary)
                    Button("Проверить команду") { speech.stop(); cancelAI(); prepare() }.disabled(busy || speech.requesting)
                    if GLocalAI.available {
                        Button { askAI() } label: { Label(aiBusy ? "Анализ команды…" : "Уточнить с помощью ИИ", systemImage: "sparkles") }
                            .disabled(busy || aiBusy || speech.listening || speech.requesting || phase != .active || !store.canEdit || input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    } else {
                        Text("Локальный ИИ недоступен для этого устройства или языка. Обычные команды работают.").font(.caption).foregroundStyle(.secondary)
                    }
                    if let suggestion = aiProposal {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Предложение ИИ").font(.caption)
                            Text(suggestion.text)
                            Text("Сравните с вашей командой. ИИ может ошибиться.").font(.caption).foregroundStyle(.secondary)
                            Button("Использовать формулировку") {
                                guard phase == .active, store.canEdit, !busy, !speech.listening, !speech.requesting,
                                      aiProposal == suggestion,
                                      suggestion.isCurrent(source: input, requestID: aiRevision,
                                                           storeRevision: store.diagnosticRevision,
                                                           now: Date(), uptime: ProcessInfo.processInfo.systemUptime) else {
                                    cancelAI(); message = "Предложение устарело. Уточните команду заново."; return
                                }
                                input = suggestion.text; cancelAI()
                            }.disabled(phase != .active || !store.canEdit || busy || speech.listening || speech.requesting)
                            Button("Отклонить", role: .cancel) { cancelAI() }
                        }
                    }
                }
                if queryUpcoming {
                    Section("Ближайший будильник") {
                        TimelineView(.periodic(from: .now, by: 60)) { context in
                            if store.warning != nil || store.busy || store.archiveBlocked {
                                Text("Состояние системных сигналов не подтверждено")
                            } else if let next = UpcomingAlarm.next(in: store.records, after: context.date) {
                                VStack(alignment: .leading) {
                                    Text(next.date, format: .dateTime.hour().minute()).font(.largeTitle.monospacedDigit())
                                    Text(next.record.label)
                                    Text(next.date, format: .dateTime.weekday(.wide).day().month(.wide))
                                }
                            } else { Text("Нет включённых будильников") }
                        }
                        Text("По расписанию. Активное откладывание не учитывается.").font(.caption).foregroundStyle(.secondary)
                    }
                }
                if let request = readQuery, let result = readResult {
                    Section(request.query.title) {
                        if let readStamp, phase == .active,
                           readStamp.isCurrent(revision: store.diagnosticRevision, uptime: ProcessInfo.processInfo.systemUptime, date: Date()) {
                            GCoreReadView(result: result)
                        } else {
                            Label("Ответ устарел. Обновите его.", systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
                        }
                        if let readAt { Text("Снимок на " + readAt.formatted(date: .omitted, time: .standard)).font(.caption).foregroundStyle(.secondary) }
                        Button("Обновить ответ") { performRead(request) }.disabled(busy || speech.listening || speech.requesting)
                        Text("Только чтение. Никакие сигналы не изменяются.").font(.caption).foregroundStyle(.secondary)
                    }
                }
                if let preview {
                    Section("Подтверждение") {
                        Text(preview.clockText).font(.largeTitle.monospacedDigit())
                        Text(preview.repeatText)
                        LabeledContent("Сигнал", value: preview.tone?.title ?? "Системный")
                        LabeledContent("Отложить", value: preview.snooze?.title ?? "Выключено")
                        if let original {
                            Text("Было: \(original.clockText) · \(original.enabled ? "включён" : "выключен")")
                            Text("Станет: \(preview.clockText) · \(preview.enabled ? "включён" : "выключен")")
                        }
                        if let expected { Text("Первый сигнал: \(expected.formatted(date: .abbreviated, time: .shortened))") }
                        else { Text("Сигнал отключён") }
                        Button(original == nil ? "Установить будильник" : "Подтвердить изменение") { Task { await confirm() } }.disabled(busy || !store.canEdit || speech.listening || speech.requesting || aiBusy || aiProposal != nil)
                    }
                }
                if preview != nil, original == nil, let context = draftContext {
                    Section("Уточнить черновик") {
                        TextField("Например: а на восемь или по выходным", text: $followup)
                            .disabled(busy || speech.listening || speech.requesting)
                        Button("Применить уточнение") {
                            do {
                                let refined = try context.refine(followup, now: .now)
                                input = GCoreDraftContext.canonical(refined)
                                followup = ""; draftContext = nil; preview = nil; expected = nil
                            } catch { message = "Уточнение не распознано или устарело. Проверьте исходную команду заново." }
                        }.disabled(busy || speech.listening || speech.requesting || followup.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        Text("Уточнение действует только на несохранённый черновик. После изменения проверьте полную команду и подтвердите её.").font(.caption).foregroundStyle(.secondary)
                    }
                }
                if let message { Text(message).foregroundStyle(.orange) }
            }.navigationTitle("Команда G").toolbar { ToolbarItem(placement: .cancellationAction) { Button("Закрыть") { dismiss() }.disabled(busy) } }.interactiveDismissDisabled(busy)
            .onAppear { if !input.isEmpty { prepare() } }
            .onChange(of: speech.transcript) { _, value in if speech.listening || !value.isEmpty || speech.error != nil { input = value } }
            .onChange(of: phase) { _, value in if value == .background || (value == .inactive && speech.listening) { speech.stop(); cancelAI(); readQuery = nil; readResult = nil; readAt = nil; readStamp = nil; draftContext = nil; followup = "" } }
            .onChange(of: phase) { _, value in if value != .active { readStamp = nil; cancelAI() } }
            .onChange(of: store.diagnosticRevision) { _, value in
                if readStamp?.revision != value { readStamp = nil }
                if aiBusy || aiProposal != nil { cancelAI() }
            }
            .onChange(of: store.canEdit) { _, value in if !value { cancelAI() } }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in readStamp = nil; cancelAI() }
            .task(id: readStamp) {
                guard let observed = readStamp else { return }
                do { try await Task.sleep(for: .seconds(observed.remaining(at: ProcessInfo.processInfo.systemUptime))) } catch { return }
                guard !Task.isCancelled, readStamp == observed else { return }
                readStamp = nil
            }
            .onChange(of: store.ringing?.id) { _, value in if value != nil { speech.stop(); cancelAI(); draftContext = nil; followup = "" } }
            .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification)) { _ in if speech.listening { speech.stop() } }
            .onReceive(NotificationCenter.default.publisher(for: .AVAudioEngineConfigurationChange)) { _ in if speech.listening { speech.stop() } }
            .onDisappear { speech.stop(); cancelAI() }
        }
    }
    private func cancelAI() {
        aiRevision = UUID(); aiTask?.cancel(); aiTask = nil; aiBusy = false; aiProposal = nil
    }
    private func askAI() {
        guard phase == .active, store.canEdit, !busy, !aiBusy, !speech.listening, !speech.requesting else { return }
        cancelAI()
        preview = nil; expected = nil; original = nil; preparedInput = nil; draftContext = nil; followup = ""
        queryUpcoming = false; readQuery = nil; readResult = nil; readAt = nil; readStamp = nil
        let source = input, revision = aiRevision, storeRevision = store.diagnosticRevision
        aiBusy = true; message = nil
        aiTask = Task { @MainActor in
            defer { if aiRevision == revision { aiBusy = false; aiTask = nil } }
            do {
                let suggestion = try await GLocalAI.suggest(source)
                guard !Task.isCancelled, aiRevision == revision, input == source,
                      phase == .active, store.canEdit, store.diagnosticRevision == storeRevision,
                      !busy, !speech.listening, !speech.requesting else { return }
                aiProposal = try GAIProposal.Review(text: suggestion, source: source, requestID: revision,
                                                      storeRevision: storeRevision, createdAt: Date(),
                                                      uptime: ProcessInfo.processInfo.systemUptime)
            } catch {
                guard !Task.isCancelled, aiRevision == revision else { return }
                message = "ИИ не смог уточнить команду. Используйте обычный ввод."
            }
        }
    }
    private func prepare() {
        preview = nil; expected = nil; original = nil; message = nil; queryUpcoming = false; readQuery = nil; readResult = nil; readAt = nil; readStamp = nil; draftContext = nil; followup = ""
        do {
            switch try GCoreRequest(text: input).interpret() {
            case .upcoming: queryUpcoming = true
            case .read(let request): performRead(request)
            case .prepare(let command):
                let now = Date()
                var r = GPreferences.current.applying(to: try command.draft(now: now))
                r.id = draftID; preparedInput = input; preview = r; expected = r.nextOccurrence(after: now)
                draftContext = GCoreDraftContext(command: command, preparedAt: now)
            case .edit(let command):
                store.refresh()
                guard !store.archiveBlocked, !store.busy else { throw AlarmEditCommand.Failure.stale }
                let current = try command.resolve(in: store.records)
                let next = try command.applying(to: current)
                original = current; preparedInput = input; preview = next; expected = next.enabled ? next.nextOccurrence(after: Date()) : nil
            }
        }
        catch { message = error.localizedDescription }
    }
    private func performRead(_ request: GCoreReadRequest) {
        do {
            guard phase == .active else { readStamp = nil; return }
            let uptime = ProcessInfo.processInfo.systemUptime
            let report = store.diagnose()
            let now = Date()
            let profile = GPreferences.profile
            let minutes = profile.sleepMinutes
            let preparation = profile.sleepPreparation
            try request.validate()
            readResult = try GBridge.read(.init(query: request.query), records: store.records, diagnostics: report,
                                          sleepMinutes: minutes, preparationMinutes: preparation, now: now)
            readQuery = request; readAt = report.checkedAt
            readStamp = GGuardian.ObservationStamp(revision: store.diagnosticRevision, uptime: uptime, checkedAt: report.checkedAt)
        } catch { message = error.localizedDescription; readResult = nil; readQuery = nil; readAt = nil; readStamp = nil }
    }
    @MainActor private func confirm() async {
        guard !busy, !speech.listening, !speech.requesting, !aiBusy, aiProposal == nil, store.canEdit, phase == .active, preparedInput == input, let preview else { return }
        speech.stop()
        busy = true; defer { busy = false }
        do {
            let now = Date()
            let record: AlarmRecord
            if let original {
                guard case .edit(let command) = try GCoreRequest(text: input).interpret(), try command.resolve(in: store.records) == original else { throw AlarmEditCommand.Failure.stale }
                record = try command.applying(to: original)
            } else {
                var draft = GPreferences.current.applying(to: try GCoreRequest(text: input).prepare().draft(now: now))
                draft.id = draftID; record = draft
            }
            guard record == preview, (record.enabled ? record.nextOccurrence(after: now) : nil) == expected else {
                prepare(); message = "Время изменилось. Проверьте новый первый сигнал."; return
            }
            let defaults = GPreferences.current
            let source = input
            let initial = original
            if await store.save(record, existing: initial != nil, expectedFirstSignal: expected, expectedOriginal: initial, preflight: {
                guard UIApplication.shared.applicationState == .active, input == source,
                      initial != nil || GPreferences.current == defaults else { throw AlarmServiceError.changedTime }
                if let initial {
                    guard case .edit(let command) = try GCoreRequest(text: source).interpret(),
                          try command.resolve(in: store.records) == initial else { throw AlarmEditCommand.Failure.stale }
                }
            }) { dismiss() }
            else { message = store.error ?? "Система не подтвердила сигнал."; self.preview = nil; self.expected = nil; self.original = nil }
        } catch { message = error.localizedDescription; self.preview = nil; self.expected = nil; self.original = nil }
    }
}
