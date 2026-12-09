import SwiftUI
import AppIntents

@MainActor final class CommandRouter: ObservableObject {
    static let shared = CommandRouter()
    struct Request: Identifiable { let id = UUID(); let text: String }
    @Published var request: Request?
    func open(_ text: String = "") { request = Request(text: text) }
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
struct GAlarmShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: OpenAlarmCommand(), phrases: ["Будильник в \(.applicationName)", "Set an alarm in \(.applicationName)"], shortTitle: "Будильник", systemImageName: "alarm")
    }
}
struct CommandSheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var store: AlarmStore
    @State var input: String
    @State private var message: String?
    @State private var preview: AlarmRecord?
    @State private var expected: Date?
    @State private var busy = false
    var body: some View {
        NavigationStack {
            Form {
                Section("Команда") {
                    TextField("Будильник на 07:30 по будням", text: $input, axis: .vertical).onChange(of: input) { _,_ in preview = nil; expected = nil; message = nil }.disabled(busy)
                    Text("Можно использовать диктовку клавиатуры. Пока поддерживается время цифрами или час словами после «в» или «на», ближайший сигнал, завтра (если это ближайший сигнал), будни, выходные и каждый день.").font(.caption).foregroundStyle(.secondary)
                    Button("Проверить команду") { prepare() }.disabled(busy)
                }
                if let preview, let expected {
                    Section("Подтверждение") {
                        Text(preview.clockText).font(.largeTitle.monospacedDigit())
                        Text(preview.repeatText)
                        Text("Первый сигнал: \(expected.formatted(date: .abbreviated, time: .shortened))")
                        Button("Установить будильник") { Task { await confirm() } }.disabled(busy || !store.canEdit)
                    }
                }
                if let message { Text(message).foregroundStyle(.orange) }
            }.navigationTitle("Команда G").toolbar { ToolbarItem(placement: .cancellationAction) { Button("Закрыть") { dismiss() }.disabled(busy) } }.interactiveDismissDisabled(busy)
            .onAppear { if !input.isEmpty { prepare() } }
        }
    }
    private func prepare() {
        preview = nil; expected = nil; message = nil
        do { let now = Date(); let r = try GCoreRequest(text: input).prepare().draft(now: now); preview = r; expected = r.nextOccurrence(after: now) }
        catch { message = error.localizedDescription }
    }
    @MainActor private func confirm() async {
        guard !busy, let expected else { return }; busy = true; defer { busy = false }
        do {
            let now = Date(); let record = try GCoreRequest(text: input).prepare().draft(now: now)
            guard record.nextOccurrence(after: now) == expected else { prepare(); message = "Время изменилось. Проверьте новый первый сигнал."; return }
            if await store.save(record, expectedFirstSignal: expected) { dismiss() } else { message = store.error ?? "Система не подтвердила сигнал."; preview = nil; self.expected = nil }
        } catch { message = error.localizedDescription; preview = nil; self.expected = nil }
    }
}
