import SwiftUI
import ActivityKit
import UIKit

@main struct GAlarmApp: App {
    @StateObject private var store = AlarmStore()
    var body: some Scene { WindowGroup { HomeView(store: store).preferredColorScheme(.dark) } }
}
private let accent = GDesign.accent
private let dangerAccent = GDesign.danger
private let bg = GDesign.background
private struct WeatherRefreshKey: Equatable { let active: Bool; let hasCity: Bool }
struct HomeView: View {
    @ObservedObject var store: AlarmStore
    @Environment(\.scenePhase) private var phase
    @State private var editing: AlarmEditorSession?
    @ObservedObject private var commands = CommandRouter.shared
    @State private var activeCommand: CommandRouter.Request?
    @State private var showRinging = false
    @State private var showDiagnostics = false
    @State private var showSleep = false
    @State private var showSettings = false
    @State private var revealedAlarm: UUID?
    @AppStorage("g.haptics.enabled") private var hapticsEnabled = true
    @StateObject private var weather: WeatherModel
    init(store: AlarmStore) {
        self.store = store
        _weather = StateObject(wrappedValue: WeatherModel(store: store))
    }
    private var weatherAllowed: Bool {
        GPerformance.allowsOptionalRequest(foreground: phase == .active, busy: store.busy || store.responseBusy,
            criticalActivity: store.ringing != nil, archiveBlocked: store.archiveBlocked)
    }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if let alarm = store.ringing {
                        Button { showRinging = true } label: { Label("Будильник звонит: \(alarm.label)", systemImage: "bell.fill") }.buttonStyle(.borderedProminent)
                    }
                    TimeHeader(weather: weather, optionalAllowed: weatherAllowed)
                    UpcomingAlarmCard(records: store.records, unconfirmed: store.warning != nil || store.busy || store.archiveBlocked)
                    MorningBriefView(weather: weather, store: store, stopRevision: store.confirmedStopRevision, alarmRinging: store.ringing != nil)
                    Button { commands.open() } label: { Label("Команда G", systemImage: "mic").frame(maxWidth: .infinity, alignment: .leading) }.buttonStyle(.bordered).disabled(!store.canEdit || store.ringing != nil)
                    HStack(spacing: 10) {
                        Button { showDiagnostics = true } label: { Label("Диагностика", systemImage: "checkmark.shield").frame(maxWidth: .infinity) }
                        Button { showSleep = true } label: { Label("G Sleep", systemImage: "moon.stars").frame(maxWidth: .infinity) }
                    }.buttonStyle(.bordered).disabled(store.ringing != nil)
                    Button { showSettings = true } label: { Label("Настройки", systemImage: "gearshape").frame(maxWidth: .infinity, alignment: .leading) }.buttonStyle(.bordered).disabled(store.ringing != nil)
                    if let warning = store.warning { Label(warning, systemImage: "exclamationmark.triangle").font(.footnote).foregroundStyle(.orange).accessibilityAddTraits(.updatesFrequently) }
                    HStack { Text("Будильники").font(.title2.bold()); Spacer(); Button { editing = AlarmEditorSession(newRecord: GPreferences.current.applying(to: AlarmRecord(enabled: true))) } label: { Image(systemName: "plus").font(.title2).frame(width: 48, height: 48).background(accent.opacity(0.16), in: Circle()) }.accessibilityLabel("Добавить будильник").accessibilityIdentifier("g.home.add").disabled(!store.canEdit) }
                    if store.records.isEmpty { ContentUnavailableView("Нет будильников", systemImage: "alarm", description: Text("Нажмите +, чтобы создать первый.")) }
                    ForEach(store.records.sorted { ($0.hour, $0.minute) < ($1.hour, $1.minute) }) { item in
                        AlarmSwipeRow(item: item, revealed: $revealedAlarm, canEdit: store.canEdit, remove: { _ = store.remove(item) }) {
                        HStack {
                            Button { if revealedAlarm != nil { revealedAlarm = nil } else { editing = AlarmEditorSession(existing: item) } } label: { VStack(alignment: .leading, spacing: 5) { Text(item.clockText).font(.system(size: 43, weight: .light, design: .rounded)).monospacedDigit(); Text(item.label).font(.headline); Text(item.repeatText).font(.caption).foregroundStyle(.secondary); if let snooze = item.snooze { Label(snooze.title, systemImage: "clock.arrow.circlepath").font(.caption2).foregroundStyle(accent) }; if item.islandLeadTime != nil { Label("Островок за 5 мин", systemImage: "timer").font(.caption2).foregroundStyle(accent) } }.frame(maxWidth: .infinity, alignment: .leading) }.buttonStyle(.plain).accessibilityIdentifier("g.home.alarm." + item.id.uuidString).disabled(!store.canEdit)
                            Toggle("Будильник \(item.clockText)", isOn: Binding(get: { item.enabled }, set: { value in Task { await store.setEnabled(item, value) } })).labelsHidden().tint(accent).disabled(!store.canEdit)
                        }.padding(18)
                        .background(GDesign.card, in: RoundedRectangle(cornerRadius: GDesign.cardRadius))
                        .overlay(alignment: .topTrailing) {
                            if item.isProtectedFromDeletion { Image(systemName: "lock.fill").font(.caption2).foregroundStyle(dangerAccent).shadow(color: dangerAccent.opacity(0.7), radius: 3).padding(10).accessibilityLabel("Защищён от удаления") }
                        }
                        }
                        .contextMenu { if !item.isProtectedFromDeletion { Button("Удалить", role: .destructive) { _ = store.remove(item) }.disabled(!store.canEdit) } }
                        .transition(.asymmetric(insertion: .opacity, removal: .move(edge: .leading).combined(with: .opacity)))
                    }
                }.padding(20)
            }.background(bg).navigationTitle("G Alarm").tint(accent)
            .onOpenURL { url in
                guard let route = GAlarmRoute(url: url) else { return }
                store.refresh()
                if route == .home {
                    if store.ringing != nil && editing == nil && activeCommand == nil && !showDiagnostics && !showSleep && !showSettings { showRinging = true }
                    return
                }
                guard GAlarmRoute.canPresent(editorOpen: editing != nil || showDiagnostics || showSleep || showSettings, commandOpen: activeCommand != nil, ringing: store.ringing != nil || showRinging, canEdit: store.canEdit) else { return }
                if route == .new { editing = AlarmEditorSession(newRecord: GPreferences.current.applying(to: AlarmRecord(enabled: true))) }
                if route == .command { commands.open() }
            }
            .sheet(isPresented: $showDiagnostics, onDismiss: presentRingingIfReady) { GDiagnosticsView(store: store) }
            .sheet(isPresented: $showSleep, onDismiss: presentRingingIfReady) { GSleepView(store: store) }
            .sheet(isPresented: $showSettings, onDismiss: presentRingingIfReady) { GSettingsView(store: store) }
            .sheet(item: $activeCommand, onDismiss: presentRingingIfReady) { request in
                switch request.payload {
                case .command(let text): CommandSheet(store: store, input: text)
                case .bridge(let handoff): GBridgeSheet(store: store, handoff: handoff)
                }
            }
            .onChange(of: commands.incoming?.id) { _, _ in acceptCommandIfReady() }
            .fullScreenCover(isPresented: $showRinging) {
                if let alarm = store.ringing {
                    RingingView(alarm: alarm, busy: store.responseBusy || store.busy) { snooze in store.respondToAlarm(alarm.id, snooze: snooze) }
                } else { Color.black.onAppear { showRinging = false } }
            }
            .onChange(of: store.ringing?.id) { _, id in if id == nil { showRinging = false } else if editing == nil && activeCommand == nil && !showDiagnostics && !showSleep && !showSettings { showRinging = true } }
            .sheet(item: $editing, onDismiss: presentRingingIfReady) { session in
                AlarmEditor(store: store, session: session, save: { next in
                    await store.save(next, existing: session.isExisting, expectedOriginal: session.original)
                }, remove: {
                    guard let original = session.original else { return false }
                    return store.remove(original, expectedOriginal: original)
                })
            }
            .alert("G Alarm", isPresented: Binding(get: { store.error != nil }, set: { if !$0 { store.error = nil } })) { Button("OK") { store.error = nil } } message: { Text(store.error ?? "") }
            .onChange(of: weatherAllowed, initial: true) { _, allowed in
                if !allowed { weather.suspend() }
            }
            .task(id: WeatherRefreshKey(active: weatherAllowed, hasCity: weather.place != nil)) {
                // A selected city's first manual load owns its own request.
                // A new task must not suspend that load just because there was no city before.
                guard !Task.isCancelled, weatherAllowed, weather.place != nil else { return }
                while !Task.isCancelled {
                    await weather.refresh()
                    guard !Task.isCancelled, let interval = GRefreshPolicy.weatherInterval(lowPower: ProcessInfo.processInfo.isLowPowerModeEnabled, hasCity: weather.place != nil) else { return }
                    do { try await Task.sleep(for: .seconds(interval)) } catch { break }
                }
            }
            .task { store.refresh(); presentRingingIfReady(); acceptCommandIfReady(); await store.monitor() }.onChange(of: phase) { _, value in if value == .active { store.refresh(); presentRingingIfReady(); acceptCommandIfReady() } }
            .sensoryFeedback(.selection, trigger: revealedAlarm) { _, next in hapticsEnabled && next != nil }
        }
    }
    private func acceptCommandIfReady() {
        guard phase == .active, let request = commands.take() else { return }
        guard GAlarmRoute.canPresent(editorOpen: editing != nil || showDiagnostics || showSleep || showSettings,
                                    commandOpen: activeCommand != nil, ringing: store.ringing != nil || showRinging,
                                    canEdit: store.canEdit) else { return }
        activeCommand = request
    }
    private func presentRingingIfReady() {
        if store.ringing != nil && editing == nil && activeCommand == nil && !showDiagnostics && !showSleep && !showSettings { showRinging = true }
    }
}
private struct AlarmSwipeRow<Content: View>: View {
    let item: AlarmRecord
    @Binding var revealed: UUID?
    let canEdit: Bool
    let remove: () -> Void
    @ViewBuilder let content: () -> Content
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var width: CGFloat = 0
    @AppStorage("g.haptics.enabled") private var hapticsEnabled = true
    @GestureState private var drag: SwipeDrag = .init()
    private struct SwipeDrag {
        var horizontal: Bool?
        var delta: CGFloat = 0
    }
    private var allowed: Bool { canEdit && !item.isProtectedFromDeletion }
    private var base: CGFloat { allowed && revealed == item.id ? min(width, CGFloat(GMotion.revealWidth)) : 0 }
    private var distance: CGFloat {
        guard allowed else { return 0 }
        return max(0, min(width, base - drag.delta))
    }
    private var armed: Bool { AlarmSwipePolicy.shouldDelete(distance: Double(distance), width: Double(width)) }
    var body: some View {
        content()
            .offset(x: -distance)
            .background(alignment: .trailing) {
                if allowed, distance > 0 {
                    Button(role: .destructive) {
                        guard revealed == item.id else { return }
                        withAnimation(reduceMotion ? nil : .easeInOut(duration: GMotion.settleDuration)) { revealed = nil; remove() }
                    } label: {
                        Image(systemName: "trash")
                            .font(.system(size: 20, weight: .medium))
                            .foregroundStyle(.white)
                            .frame(width: max(0, distance - 8), height: 52)
                            .background(dangerAccent, in: Capsule())
                            .clipped()
                    }.buttonStyle(GStableButtonStyle())
                    .padding(.trailing, 4)
                    .accessibilityLabel("Удалить будильник")
                    .allowsHitTesting(drag.horizontal != true && revealed == item.id)
                }
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .clipShape(RoundedRectangle(cornerRadius: GDesign.cardRadius))
            .simultaneousGesture(
                DragGesture(minimumDistance: 8, coordinateSpace: .global)
                    .updating($drag) { value, state, transaction in
                        guard allowed, width > 0 else { return }
                        if state.horizontal == nil { state.horizontal = GMotion.horizontal(dx: Double(value.translation.width), dy: Double(value.translation.height)) }
                        if state.horizontal == true { transaction.animation = nil; state.delta = value.translation.width }
                    }
                    .onEnded { value in
                        guard allowed, width > 0 else { return }
                        let result = GMotion.settle(dx: Double(value.translation.width), dy: Double(value.translation.height), width: Double(width), revealed: revealed == item.id, allowed: allowed)
                        withAnimation(reduceMotion ? nil : .easeOut(duration: GMotion.settleDuration)) {
                            switch result {
                            case .delete: revealed = nil; remove()
                            case .revealed: revealed = item.id
                            case .closed: if revealed == item.id { revealed = nil }
                            }
                        }
                    }
            )
            .animation(drag.horizontal == true || reduceMotion ? nil : .easeOut(duration: GMotion.settleDuration), value: distance)
            .sensoryFeedback(.impact(weight: .medium), trigger: armed) { _, next in hapticsEnabled && next && drag.horizontal == true }
    }
}
struct UpcomingAlarmCard: View {
    let records: [AlarmRecord]
    let unconfirmed: Bool

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            VStack(alignment: .leading, spacing: 8) {
                Label("Ближайший по расписанию", systemImage: "alarm").font(.subheadline.weight(.semibold)).foregroundStyle(accent)
                if unconfirmed {
                    Text("Состояние сигналов не подтверждено").font(.headline)
                } else if let next = UpcomingAlarm.next(in: records, after: context.date) {
                    Text(next.date, format: .dateTime.hour().minute()).font(.system(.largeTitle, design: .rounded).weight(.medium)).monospacedDigit()
                    Text(next.date, format: .dateTime.weekday(.wide).day().month(.wide)).font(.subheadline)
                    Text(next.record.label).font(.caption).foregroundStyle(.secondary)
                } else {
                    Text("Нет включённых будильников").font(.headline)
                }
                Text("Расчёт по сохранённому расписанию; не учитывает активное откладывание.").font(.caption2).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(18)
            .background(.white.opacity(0.055), in: RoundedRectangle(cornerRadius: GDesign.cardRadius))
        }
    }
}
struct TimeHeader: View {
    @ObservedObject var weather: WeatherModel
    let optionalAllowed: Bool
    private func skyTint(_ period: DayPeriod) -> Color {
        switch period {
        case .night: Color(red: 0.22, green: 0.28, blue: 0.52)
        case .morning: Color(red: 0.55, green: 0.33, blue: 0.28)
        case .day: Color(red: 0.16, green: 0.45, blue: 0.65)
        case .evening: Color(red: 0.46, green: 0.27, blue: 0.43)
        }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            let period = DayPeriod.at(context.date)
            let title = period.greeting
            let icon = period.symbol
            HStack { VStack(alignment: .leading, spacing: 6) { Text(title).font(.title3.bold()); Text(context.date, format: .dateTime.weekday(.wide).day().month(.wide)).font(.subheadline).foregroundStyle(.secondary) }; Spacer(); Image(systemName: icon).font(.system(size: 46)).foregroundStyle(period == .morning || period == .evening ? Color(red: 0.96, green: 0.72, blue: 0.45) : accent) }
        }
        WeatherHeader(model: weather, optionalAllowed: optionalAllowed)
        }
                .padding(20).background {
                    ZStack {
                        TimelineView(.periodic(from: .now, by: 60)) { context in
                            let period = DayPeriod.at(context.date)
                            RadialGradient(colors: [skyTint(period).opacity(0.48), bg], center: .topTrailing, startRadius: 4, endRadius: 280)
                        }
                        HeaderDots()
                    }.clipShape(RoundedRectangle(cornerRadius: GDesign.headerRadius))
                }
    }
}
struct AlarmEditor: View {
    @ObservedObject var store: AlarmStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @State private var record: AlarmRecord
    @FocusState private var nameFocused: Bool
    @State private var saving = false
    @State private var failure: String?
    @StateObject private var tonePreview = TonePreview()
    @State private var toneError = false
    let session: AlarmEditorSession
    let save: (AlarmRecord) async -> Bool
    let remove: () -> Bool

    init(store: AlarmStore, session: AlarmEditorSession, save: @escaping (AlarmRecord) async -> Bool, remove: @escaping () -> Bool) {
        self.store = store; self.session = session; self.save = save; self.remove = remove
        _record = State(initialValue: session.initial)
    }

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Button { dismiss() } label: {
                    Image(systemName: "xmark").font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(.white).frame(width: GDesign.controlSize, height: GDesign.controlSize)
                        .background(dangerAccent, in: Circle())
                }.buttonStyle(GStableButtonStyle()).accessibilityLabel("Закрыть редактор").accessibilityIdentifier("g.editor.close").disabled(saving)
                Spacer()
                Text("Будильник").font(.title3.bold()).accessibilityAddTraits(.isHeader)
                Spacer()
                Button {
                    guard store.canEdit else { return }
                    tonePreview.stop(); saving = true
                    Task {
                        if await save(record) { dismiss() }
                        else { saving = false; failure = "Изменение не подтверждено. Проверьте состояние будильника или откройте редактор заново." }
                    }
                } label: {
                    Image(systemName: "checkmark").font(.system(size: 19, weight: .semibold))
                        .foregroundStyle(.white).frame(width: GDesign.controlSize, height: GDesign.controlSize)
                        .background(accent, in: Circle())
                        .opacity(!record.valid || saving ? 0.45 : 1)
                }.buttonStyle(.plain).accessibilityLabel("Сохранить будильник").accessibilityIdentifier("g.editor.save").disabled(!record.valid || saving || !store.canEdit)
            }.padding(.horizontal, 16).padding(.top, 8)
            ScrollView {
                VStack(spacing: 12) {
                    card("Время", symbol: "clock") {
                        GeometryReader { geo in
                            HStack(spacing: 0) {
                                Picker("Часы", selection: $record.hour) {
                                    ForEach(0..<24, id: \.self) { Text(String(format: "%02d", $0)).font(.system(size: 42, weight: .light, design: .rounded)).tag($0) }
                                }.pickerStyle(.wheel).frame(width: max(0, (geo.size.width - 18) / 2)).clipped()
                                Text(":").font(.system(size: 36, weight: .light)).frame(width: 18).accessibilityHidden(true)
                                Picker("Минуты", selection: $record.minute) {
                                    ForEach(0..<60, id: \.self) { Text(String(format: "%02d", $0)).font(.system(size: 42, weight: .light, design: .rounded)).tag($0) }
                                }.pickerStyle(.wheel).frame(width: max(0, (geo.size.width - 18) / 2)).clipped()
                            }
                        }.frame(height: 154)
                    }
                    card("Название", symbol: "pencil") {
                        TextField("Будильник", text: $record.label)
                            .font(.headline)
                            .focused($nameFocused)
                            .accessibilityIdentifier("g.editor.name")
                            .padding(.trailing, nameFocused ? 44 : 0)
                            .padding(12)
                            .background(.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 12))
                            .overlay(alignment: .trailing) {
                                if nameFocused && !record.label.isEmpty {
                                    Button {
                                        record.label = ""
                                        nameFocused = true
                                    } label: {
                                        Image(systemName: "xmark")
                                            .font(.system(size: 12, weight: .semibold))
                                            .foregroundStyle(.secondary)
                                            .frame(width: 44, height: 44)
                                            .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel("Очистить название")
                                    .accessibilityIdentifier("g.editor.name.clear")
                                }
                            }
                    }
                    card("Повтор", symbol: "repeat") {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: 4), spacing: 5) {
                            ForEach(RepeatPreset.allCases, id: \.self) { preset in
                                Button { record.days = preset.days } label: {
                                    chip(preset.title, selected: record.days == preset.days)
                                }.buttonStyle(.plain).accessibilityAddTraits(record.days == preset.days ? .isSelected : [])
                            }
                        }
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 7), spacing: 4) {
                            ForEach(Weekday.ordered, id: \.self) { day in
                                Button {
                                    if record.days.contains(day) { record.days.remove(day) } else { record.days.insert(day) }
                                } label: { chip(day.shortTitle, selected: record.days.contains(day)) }
                                    .buttonStyle(.plain).accessibilityAddTraits(record.days.contains(day) ? .isSelected : [])
                            }
                        }
                    }
                    card("Дополнительно", symbol: "gearshape") {
                        Picker(selection: $record.tone) {
                            Text("Системный").tag(nil as AlarmTone?)
                            ForEach(AlarmTone.allCases, id: \.self) { tone in Text(tone.title).tag(Optional(tone)) }
                        } label: { Label("Сигнал", systemImage: "music.note") }
                        HStack {
                            Button("Прослушать") { if let tone = record.tone { do { try tonePreview.play(tone); toneError = false } catch { toneError = true } } }
                            Spacer()
                            Button("Остановить") { tonePreview.stop() }
                        }.font(.subheadline).disabled(record.tone == nil || store.ringing != nil)
                        if toneError { Text("Не удалось воспроизвести звук").font(.caption).foregroundStyle(.orange) }
                        Divider()
                        Toggle(isOn: $record.enabled) { Label("Включён", systemImage: "power") }.accessibilityIdentifier("g.editor.enabled")
                        Toggle(isOn: Binding(get: { record.isProtectedFromDeletion }, set: { record.deletionLocked = $0 ? true : nil })) { Label("Защита от удаления", systemImage: "lock") }.accessibilityIdentifier("g.editor.lock")
                        Divider()
                        Picker("Отложить", selection: $record.snooze) {
                            Text("Выключено").tag(nil as SnoozeInterval?)
                            ForEach(SnoozeInterval.allCases, id: \.self) { value in Text(value.title).tag(Optional(value)) }
                        }
                        Text("Откладывание требует проверки на iPhone.").font(.caption).foregroundStyle(.secondary)
                        Toggle("Отсчёт за 5 минут", isOn: Binding(get: { record.islandLeadTime != nil }, set: { record.islandLeadTime = $0 ? .five : nil }))
                        Text(ActivityAuthorizationInfo().areActivitiesEnabled ? "Системный отсчёт на Dynamic Island и экране блокировки." : "Live Activities отключены. Разрешите их или выключите отсчёт.").font(.caption).foregroundStyle(ActivityAuthorizationInfo().areActivitiesEnabled ? Color.secondary : Color.orange)
                    }
                }.padding(.horizontal, 16).padding(.bottom, 4)
            }.scrollIndicators(.hidden).accessibilityIdentifier("g.editor.scroll").disabled(saving)
            // Reserved footer for both modes: the delete control never changes the card geometry.
            Group {
                if session.isExisting {
                    Button(role: .destructive) {
                        tonePreview.stop()
                        if remove() { dismiss() }
                        else { failure = "Удаление не подтверждено. Проверьте защиту и состояние будильника." }
                    } label: {
                        Label("Удалить будильник", systemImage: "trash").foregroundStyle(dangerAccent)
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }.buttonStyle(.plain).accessibilityIdentifier("g.editor.delete").disabled(saving || !store.canEdit || !session.mayDelete(draft: record))
                        .opacity(session.mayDelete(draft: record) ? 1 : 0.42)
                } else { Color.clear.accessibilityHidden(true).allowsHitTesting(false) }
            }.frame(height: 44).padding(.horizontal, 16)
        }
        .background(bg)
        .tint(accent)
        .interactiveDismissDisabled(saving)
        .presentationDragIndicator(.hidden)
        .onDisappear { tonePreview.stop() }
        .onChange(of: phase) { _, value in if value != .active { tonePreview.stop() } }
        .onChange(of: record.tone) { _, _ in tonePreview.stop(); toneError = false }
        .onChange(of: store.ringing?.id) { _, id in if id != nil { tonePreview.stop() } }
        .alert("G Alarm", isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } })) {
            Button("OK") { failure = nil }
        } message: { Text(failure ?? "") }
    }
    private func card<Content: View>(_ title: String, symbol: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(title, systemImage: symbol).font(.subheadline.weight(.semibold)).foregroundStyle(accent)
            content()
        }.padding(14).frame(maxWidth: .infinity, alignment: .leading)
            .background(GDesign.editorSurface, in: RoundedRectangle(cornerRadius: GDesign.cardRadius))
    }
    private func chip(_ title: String, selected: Bool) -> some View {
        Text(title).font(.caption.weight(.medium)).lineLimit(1).minimumScaleFactor(0.65)
            .frame(maxWidth: .infinity, minHeight: 40)
            .background(selected ? accent.opacity(0.5) : Color.white.opacity(0.065), in: RoundedRectangle(cornerRadius: 11))
    }
}
