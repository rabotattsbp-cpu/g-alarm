import SwiftUI
import EventKit
import AVFoundation

/// Calendar access is explicitly requested, read-only at the application level, never uploaded.
@MainActor final class MorningBriefModel: ObservableObject {
    @Published private(set) var brief: MorningBrief?
    @Published private(set) var busy = false
    @Published private(set) var message: String?
    private var revision = 0
    private var loadedAt: Date?
    private let events = EKEventStore()
    private let speech = AVSpeechSynthesizer()
    func load(requestPermission: Bool) async {
        guard !busy else { return }
        busy = true; defer { busy = false }
        clear()
        let token = revision
        do {
            if requestPermission && EKEventStore.authorizationStatus(for: .event) == .notDetermined {
                _ = try await events.requestFullAccessToEvents()
            }
            guard token == revision else { return }
            let now = Date(), calendar = Calendar.current
            loadedAt = now
            guard EKEventStore.authorizationStatus(for: .event) == .fullAccess,
                  let day = calendar.dateInterval(of: .day, for: now) else {
                brief = MorningBrief.make(now: now, calendar: calendar, source: .unavailable)
                message = "Разрешить чтение календаря можно в настройках iPhone."; return
            }
            let predicate = events.predicateForEvents(withStart: day.start, end: day.end, calendars: nil)
            let items = events.events(matching: predicate).compactMap { event -> BriefEvent? in
                guard let start = event.startDate, let end = event.endDate else { return nil }
                return BriefEvent(title: event.title ?? "", start: start, end: end, allDay: event.isAllDay)
            }
            guard EKEventStore.authorizationStatus(for: .event) == .fullAccess else { return }
            brief = MorningBrief.make(now: now, calendar: calendar, source: .available(items))
        } catch { guard token == revision else { return }; message = "Не удалось прочитать календарь. Будильники работают независимо." }
    }
    func read() {
        guard let brief, let loadedAt, Calendar.current.isDateInToday(loadedAt), Date().timeIntervalSince(loadedAt) < 300 else { clear(); message = "Обновите сводку перед озвучиванием."; return }
        guard EKEventStore.authorizationStatus(for: .event) == .fullAccess || brief.eventLines.isEmpty else { clear(); return }
        speech.stopSpeaking(at: .immediate)
        guard let voice = AVSpeechSynthesisVoice(language: "ru-RU") else { message = "Русский голос недоступен в системе."; return }
        let utterance = AVSpeechUtterance(string: brief.speech)
        utterance.voice = voice; speech.speak(utterance)
    }
    func clear() { revision += 1; loadedAt = nil; speech.stopSpeaking(at: .immediate); brief = nil; message = nil }
    func stop() { speech.stopSpeaking(at: .immediate) }
}
struct MorningBriefView: View {
    @StateObject private var model = MorningBriefModel()
    @Environment(\.scenePhase) private var phase
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Сводка дня", systemImage: "sun.horizon").font(.headline)
            Text("События из календаря только на этом iPhone. Чтение и озвучивание — по запросу.").font(.caption).foregroundStyle(.secondary)
            Button(model.busy ? "Загрузка…" : "Показать сводку") { Task { await model.load(requestPermission: true) } }.disabled(model.busy)
            if let brief = model.brief {
                Text(brief.calendarLine).font(.subheadline)
                ForEach(Array(brief.eventLines.enumerated()), id: \.offset) { _, line in Text(line).font(.subheadline) }
                HStack { Button("Озвучить") { model.read() }; Button("Стоп") { model.stop() }; Spacer(); Button("Скрыть") { model.clear() } }
            }
            if let message = model.message { Text(message).font(.caption).foregroundStyle(.secondary) }
        }.frame(maxWidth: .infinity, alignment: .leading).padding(18).background(.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 22))
        .onChange(of: phase) { _, new in if new == .background { model.clear() } else if new == .inactive { model.stop() } }
        .onReceive(NotificationCenter.default.publisher(for: .EKEventStoreChanged)) { _ in model.clear() }
        .onDisappear { model.clear() }
    }
}
