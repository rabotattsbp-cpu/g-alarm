import SwiftUI
import EventKit
import AVFoundation
import UIKit

/// Calendar access is explicitly requested, read-only at the application level, never uploaded.
@MainActor final class MorningBriefModel: ObservableObject {
    @Published private(set) var brief: MorningBrief?
    @Published private(set) var busy = false
    @Published private(set) var message: String?
    @Published private(set) var upcomingEvents: [BriefEvent] = []
    @Published private(set) var calendarRead = false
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
            guard let items = readEvents(now: now, calendar: calendar) else {
                brief = MorningBrief.make(now: now, calendar: calendar, source: .unavailable)
                message = "Разрешить чтение календаря можно в настройках iPhone."; return
            }
            upcomingEvents = items; calendarRead = true
            brief = MorningBrief.make(now: now, calendar: calendar, source: .available(items))
        } catch { guard token == revision else { return }; message = "Не удалось прочитать календарь. Будильники работают независимо." }
    }
    private func readEvents(now: Date, calendar: Calendar) -> [BriefEvent]? {
        guard EKEventStore.authorizationStatus(for: .event) == .fullAccess,
              let day = calendar.dateInterval(of: .day, for: now),
              let tomorrow = calendar.date(byAdding: .day, value: 1, to: now),
              let nextDay = calendar.dateInterval(of: .day, for: tomorrow) else { return nil }
        let predicate = events.predicateForEvents(withStart: day.start, end: nextDay.end, calendars: nil)
        let items = events.events(matching: predicate).compactMap { event -> BriefEvent? in
            guard let start = event.startDate, let end = event.endDate else { return nil }
            return BriefEvent(title: event.title ?? "", start: start, end: end, allDay: event.isAllDay)
        }
        guard EKEventStore.authorizationStatus(for: .event) == .fullAccess else { return nil }
        return items
    }
    func verifyPlan(_ plan: GCalendarWakePlan, lead: GCalendarLead, defaults: GAlarmDefaults) throws {
        let now = Date(), calendar = Calendar.current
        guard UIApplication.shared.applicationState == .active,
              defaults == GPreferences.current, GPreferences.profile.lead == lead,
              let items = readEvents(now: now, calendar: calendar),
              plan.matchesConfirmation(GCalendarWakePlan.make(events: items, now: now, lead: lead, calendar: calendar)) else {
            throw AlarmServiceError.changedTime
        }
    }
    func wakePlan(lead: GCalendarLead, now: Date = .now) -> GCalendarWakePlan? {
        guard calendarRead, let loadedAt, Calendar.current.isDate(loadedAt, inSameDayAs: now),
              now >= loadedAt, now.timeIntervalSince(loadedAt) < 300,
              EKEventStore.authorizationStatus(for: .event) == .fullAccess else { return nil }
        return GCalendarWakePlan.make(events: upcomingEvents, now: now, lead: lead)
    }
    func read(weather: WeatherReport? = nil, nextAlarm: String? = nil) {
        guard let brief, let loadedAt, Calendar.current.isDateInToday(loadedAt), Date().timeIntervalSince(loadedAt) < 300 else { clear(); message = "Обновите сводку перед озвучиванием."; return }
        guard EKEventStore.authorizationStatus(for: .event) == .fullAccess || brief.eventLines.isEmpty else { clear(); return }
        speech.stopSpeaking(at: .immediate)
        guard let voice = AVSpeechSynthesisVoice(language: "ru-RU") else { message = "Русский голос недоступен в системе."; return }
        let utterance = AVSpeechUtterance(string: ([brief.greeting, weather?.speech(at: Date()), nextAlarm, brief.calendarLine].compactMap { $0 } + brief.eventLines).joined(separator: ". ") + ".")
        utterance.voice = voice; speech.speak(utterance)
    }
    func clear() { revision += 1; loadedAt = nil; speech.stopSpeaking(at: .immediate); brief = nil; upcomingEvents = []; calendarRead = false; message = nil }
    func stop() { speech.stopSpeaking(at: .immediate) }
}
struct MorningBriefView: View {
    @ObservedObject var weather: WeatherModel
    @ObservedObject var store: AlarmStore
    let stopRevision: Int
    let alarmRinging: Bool
    @AppStorage("g.brief.afterStop") private var afterStop = false
    @AppStorage("g.calendar.leadMinutes") private var preparation = 90
    @AppStorage("g.calendar.travelMinutes") private var travel = 0
    private var lead: GCalendarLead? { GCalendarLead(preparation: preparation, travel: travel) }
    @State private var proposal: GCalendarWakePlan?
    @State private var draftID = UUID()
    @State private var proposedDefaults: GAlarmDefaults?
    @State private var savingPlan = false
    @State private var planMessage: String?
    @StateObject private var model = MorningBriefModel()
    @Environment(\.scenePhase) private var phase
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Сводка дня", systemImage: "sun.horizon").font(.headline)
            Text("События сегодня и завтра только на этом iPhone. Чтение и озвучивание — по запросу.").font(.caption).foregroundStyle(.secondary)
            Toggle("Сводка после остановки будильника", isOn: $afterStop).font(.subheadline)
            Button(model.busy ? "Загрузка…" : "Показать сводку") { Task { await model.load(requestPermission: true) } }.disabled(model.busy)
            if let brief = model.brief {
                if let line = weather.report?.speech(at: Date()) { Text(line).font(.subheadline) }
                Text(brief.calendarLine).font(.subheadline)
                ForEach(Array(brief.eventLines.enumerated()), id: \.offset) { _, line in Text(line).font(.subheadline) }
                if let line = nextAlarmLine(now: .now) { Text(line).font(.subheadline) }
                HStack { Button("Озвучить") { model.read(weather: weather.report, nextAlarm: nextAlarmLine(now: .now)) }.disabled(alarmRinging || phase != .active); Button("Стоп") { model.stop() }; Spacer(); Button("Скрыть") { model.clear() } }
            }
            if model.calendarRead {
                Divider()
                Label("Будильник к событию", systemImage: "calendar.badge.clock").font(.headline)
                Stepper("Подготовка: \(preparation) мин", value: $preparation, in: 15...240, step: 15).font(.subheadline).disabled(savingPlan)
                Stepper("Дорога: \(travel) мин", value: $travel, in: 0...180, step: 15).font(.subheadline).disabled(savingPlan)
                if let lead { LabeledContent("Общий запас", value: "\(lead.total) мин") }
                Button("Рассчитать время подъёма") {
                    draftID = UUID(); proposedDefaults = GPreferences.current; proposal = lead.flatMap { model.wakePlan(lead: $0) }; planMessage = proposal == nil ? "Нет ближайшего события или данные устарели. Обновите сводку." : nil
                }.disabled(savingPlan || alarmRinging)
                if let proposal {
                    Text("Событие: " + String(proposal.event.title.prefix(100))).font(.subheadline)
                    Text(proposal.event.start, format: .dateTime.weekday(.wide).hour().minute()).font(.caption)
                    LabeledContent("Подъём") { Text(proposal.wake, format: .dateTime.weekday(.abbreviated).hour().minute()) }
                    if proposal.hasEarlierAlarm(records: store.records, now: .now) {
                        Text("На этот день уже есть более ранний сигнал или сигнал в то же время.").font(.caption).foregroundStyle(.secondary)
                    }
                    if proposal.draft != nil {
                        if let proposedDefaults {
                            LabeledContent("Сигнал", value: proposedDefaults.tone?.title ?? "Системный")
                            LabeledContent("Отложить", value: proposedDefaults.snooze?.title ?? "Выключено")
                        }
                        Button("Подтвердить будильник") { Task { await confirmPlan(proposal) } }.disabled(savingPlan || !store.canEdit || alarmRinging)
                    } else { Text("Это время уже прошло или ещё не является ближайшим срабатыванием. Сигнал не создан.").font(.caption).foregroundStyle(.orange) }
                    Button("Отмена", role: .cancel) { self.proposal = nil }.disabled(savingPlan)
                }
                if let planMessage { Text(planMessage).font(.caption).foregroundStyle(.secondary) }
                Text("Время подготовки и дороги задаётся вручную. Маршрут и пробки не рассчитываются; календарь не изменяется.").font(.caption2).foregroundStyle(.secondary)
            }
            if let message = model.message { Text(message).font(.caption).foregroundStyle(.secondary) }
        }.frame(maxWidth: .infinity, alignment: .leading).padding(18).background(.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 22))
        .onChange(of: stopRevision) { _, _ in if afterStop && phase == .active { Task { await model.load(requestPermission: false) } } }
        .onChange(of: alarmRinging) { _, ringing in if ringing { model.stop(); proposal = nil } }
        .onChange(of: preparation) { _, _ in proposal = nil; planMessage = nil }
        .onChange(of: travel) { _, _ in proposal = nil; planMessage = nil }
        .onChange(of: model.calendarRead) { _, ready in if !ready { proposal = nil } }
        .onChange(of: phase) { _, new in if new == .background { model.clear() } else if new == .inactive { model.stop() } }
        .onReceive(NotificationCenter.default.publisher(for: .EKEventStoreChanged)) { _ in model.clear() }
        .onDisappear { model.clear() }
    }
    private func nextAlarmLine(now: Date) -> String? {
        guard store.warning == nil, !store.busy, !store.archiveBlocked, let next = UpcomingAlarm.next(in: store.records, after: now) else { return nil }
        return "Ближайший по расписанию: " + next.date.formatted(date: .abbreviated, time: .shortened)
    }
    private func confirmPlan(_ plan: GCalendarWakePlan) async {
        guard !savingPlan, !alarmRinging, store.canEdit, let draft = plan.draft, let defaults = proposedDefaults else { return }
        guard let proposedLead = lead else { return }
        savingPlan = true; defer { savingPlan = false }
        // Refresh calendar without asking for permission again; never schedule a stale suggestion.
        await model.load(requestPermission: false)
        guard !alarmRinging, phase == .active, let lead, lead == proposedLead, plan.matchesConfirmation(model.wakePlan(lead: lead)), defaults == GPreferences.current else {
            proposal = nil; planMessage = "Событие или время изменилось. Рассчитайте заново."; return
        }
        var record = defaults.applying(to: draft); record.id = draftID
        let saved = await store.save(record, expectedFirstSignal: plan.wake, preflight: {
            try model.verifyPlan(plan, lead: proposedLead, defaults: defaults)
        })
        if saved { proposal = nil; planMessage = "Будильник сохранён." }
        else { proposal = nil; planMessage = store.error ?? "Система не подтвердила сигнал." }
    }
}
