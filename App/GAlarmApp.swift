import SwiftUI

@main struct GAlarmApp: App {
    @StateObject private var store = AlarmStore()
    var body: some Scene { WindowGroup { HomeView(store: store).preferredColorScheme(.dark) } }
}
private let accent = Color(red: 0.34, green: 0.68, blue: 0.96)
private let bg = Color(red: 0.035, green: 0.055, blue: 0.085)
struct HomeView: View {
    @ObservedObject var store: AlarmStore
    @Environment(\.scenePhase) private var phase
    @State private var editing: AlarmRecord?
    @ObservedObject private var commands = CommandRouter.shared
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    TimeHeader()
                    MorningBriefView()
                    Button { commands.open() } label: { Label("Команда G", systemImage: "mic").frame(maxWidth: .infinity, alignment: .leading) }.buttonStyle(.bordered).disabled(!store.canEdit)
                    if let warning = store.warning { Label(warning, systemImage: "exclamationmark.triangle").font(.footnote).foregroundStyle(.orange).accessibilityAddTraits(.updatesFrequently) }
                    HStack { Text("Будильники").font(.title2.bold()); Spacer(); Button { editing = AlarmRecord(enabled: true) } label: { Image(systemName: "plus").font(.title2).frame(width: 48, height: 48).background(accent.opacity(0.16), in: Circle()) }.accessibilityLabel("Добавить будильник").disabled(!store.canEdit) }
                    if store.records.isEmpty { ContentUnavailableView("Нет будильников", systemImage: "alarm", description: Text("Нажмите +, чтобы создать первый.")) }
                    ForEach(store.records.sorted { ($0.hour, $0.minute) < ($1.hour, $1.minute) }) { item in
                        HStack {
                            Button { editing = item } label: { VStack(alignment: .leading, spacing: 5) { Text(item.clockText).font(.system(size: 43, weight: .light, design: .rounded)).monospacedDigit(); Text(item.label).font(.headline); Text(item.repeatText).font(.caption).foregroundStyle(.secondary); if let snooze = item.snooze { Label(snooze.title, systemImage: "clock.arrow.circlepath").font(.caption2).foregroundStyle(accent) } }.frame(maxWidth: .infinity, alignment: .leading) }.buttonStyle(.plain).disabled(!store.canEdit)
                            Toggle("Будильник \(item.clockText)", isOn: Binding(get: { item.enabled }, set: { value in Task { await store.setEnabled(item, value) } })).labelsHidden().tint(accent).disabled(!store.canEdit)
                        }.padding(18).background(.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 22)).contextMenu { Button("Удалить", role: .destructive) { store.remove(item) }.disabled(!store.canEdit) }
                    }
                }.padding(20)
            }.background(bg).navigationTitle("G Alarm").tint(accent)
            .onOpenURL { url in if url.scheme == "galarm", url.host == "new", url.path.isEmpty, url.query == nil, store.canEdit { editing = AlarmRecord(enabled: true) } }
            .sheet(item: $commands.request) { request in CommandSheet(store: store, input: request.text) }
            .sheet(item: $editing) { item in
                let existing = store.records.contains { $0.id == item.id }
                AlarmEditor(record: item) { next in await store.save(next, existing: existing) }
            }
            .alert("G Alarm", isPresented: Binding(get: { store.error != nil }, set: { if !$0 { store.error = nil } })) { Button("OK") { store.error = nil } } message: { Text(store.error ?? "") }
            .task { store.refresh(); await store.monitor() }.onChange(of: phase) { _, value in if value == .active { store.refresh() } }
        }
    }
}
struct TimeHeader: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            let period = DayPeriod.at(context.date)
            let title = period.greeting
            let icon = period.symbol
            HStack { VStack(alignment: .leading, spacing: 6) { Text(title).font(.title3.bold()); Text(context.date, format: .dateTime.weekday(.wide).day().month(.wide)).font(.subheadline).foregroundStyle(.secondary) }; Spacer(); Image(systemName: icon).font(.system(size: 34)).foregroundStyle(period == .morning || period == .evening ? Color(red: 0.96, green: 0.72, blue: 0.45) : accent) }
        }
        WeatherHeader()
        }
                .padding(20).background {
                    ZStack {
                        LinearGradient(colors: [accent.opacity(0.14), .white.opacity(0.035)], startPoint: .topTrailing, endPoint: .bottomLeading)
                        HeaderDots()
                    }.clipShape(RoundedRectangle(cornerRadius: 24))
                }
    }
}
struct AlarmEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State var record: AlarmRecord
    @State private var saving = false
    @State private var failed = false
    let save: (AlarmRecord) async -> Bool
    private var time: Binding<Date> { Binding(get: { Calendar.current.date(from: DateComponents(hour: record.hour, minute: record.minute)) ?? .now }, set: { d in let c = Calendar.current.dateComponents([.hour,.minute], from: d); record.hour = c.hour ?? 7; record.minute = c.minute ?? 0 }) }
    var body: some View {
        NavigationStack { Form {
            DatePicker("Время", selection: time, displayedComponents: .hourAndMinute).datePickerStyle(.wheel).labelsHidden()
            TextField("Название", text: $record.label)
            Section("Повтор") { ForEach(Weekday.ordered, id: \.self) { day in Toggle(day.shortTitle, isOn: Binding(get: { record.days.contains(day) }, set: { yes in if yes { record.days.insert(day) } else { record.days.remove(day) } })) } }
            Toggle("Включён", isOn: $record.enabled)
            Section("Сигнал") {
                Text("Звук: системный").foregroundStyle(.secondary)
                Picker("Отложить", selection: $record.snooze) {
                    Text("Выключено").tag(nil as SnoozeInterval?)
                    ForEach(SnoozeInterval.allCases, id: \.self) { value in Text(value.title).tag(Optional(value)) }
                }
                if record.snooze != nil { Text("Экспериментальная функция. Нужна проверка на iPhone.").font(.caption).foregroundStyle(.secondary) }
            }
        }.navigationTitle("Будильник").toolbar { ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() }.disabled(saving) }; ToolbarItem(placement: .confirmationAction) { Button("Сохранить") { saving = true; Task { if await save(record) { dismiss() } else { saving = false; failed = true } } }.disabled(!record.valid || saving) } }.tint(accent).interactiveDismissDisabled(saving).alert("Не удалось сохранить", isPresented: $failed) { Button("OK") {} } message: { Text("Проверьте разрешения и состояние будильников. Изменения могли частично примениться.") } }
    }
}
