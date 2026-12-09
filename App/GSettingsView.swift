import SwiftUI
import UniformTypeIdentifiers
import Foundation
import UIKit

enum GPreferences {
    static var current: GAlarmDefaults { profile.alarmDefaults }
    static var profile: GProfile {
        let defaults = UserDefaults.standard
        let p = GProfile(toneKey: defaults.string(forKey: "g.defaults.tone") ?? "",
                         snoozeMinutes: defaults.integer(forKey: "g.defaults.snooze"),
                         sleepMinutes: defaults.object(forKey: "g.sleep.minutes") as? Int ?? 480,
                         sleepPreparation: defaults.object(forKey: "g.sleep.preparation") as? Int ?? 15,
                         calendarPreparation: defaults.object(forKey: "g.calendar.leadMinutes") as? Int ?? 90,
                         travelMinutes: defaults.integer(forKey: "g.calendar.travelMinutes"),
                         haptics: defaults.object(forKey: "g.haptics.enabled") as? Bool ?? true)
        return p
    }
    static func apply(_ profile: GProfile) throws {
        try profile.validate()
        let defaults = UserDefaults.standard
        defaults.set(profile.toneKey, forKey:"g.defaults.tone")
        defaults.set(profile.snoozeMinutes, forKey:"g.defaults.snooze")
        defaults.set(profile.sleepMinutes, forKey:"g.sleep.minutes")
        defaults.set(profile.sleepPreparation, forKey:"g.sleep.preparation")
        defaults.set(profile.calendarPreparation, forKey:"g.calendar.leadMinutes")
        defaults.set(profile.travelMinutes, forKey:"g.calendar.travelMinutes")
        defaults.set(profile.haptics, forKey:"g.haptics.enabled")
    }
}
struct GBackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    let bytes: Data
    init(bytes: Data) { self.bytes = bytes }
    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents, data.count <= GProtectedBackup.maxBytes else { throw GAlarmBackup.Failure.tooLarge }
        bytes = data
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: bytes) }
}

struct GSettingsView: View {
    @ObservedObject var store: AlarmStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @AppStorage("g.defaults.tone") private var toneKey = ""
    @AppStorage("g.defaults.snooze") private var snoozeMinutes = 0
    @AppStorage("g.haptics.enabled") private var haptics = true
    @StateObject private var preview = TonePreview()
    @State private var document: GBackupDocument?
    @State private var pendingProfile: GProfile?
    @State private var profileBaseline: GProfile?
    @State private var exportingProfile = false
    @State private var exporting = false
    @State private var importing = false
    @State private var pending: GAlarmBackup?
    @State private var encryptedImport: Data?
    @State private var importKey = ""
    @State private var exportKey: String?
    @State private var keySaved = false
    @State private var message: String?
    var body: some View {
        NavigationStack {
            Form {
                Section("Новые будильники и G Core") {
                    Picker("Сигнал по умолчанию", selection: $toneKey) {
                        Text("Системный").tag("")
                        ForEach(AlarmTone.allCases, id: \.self) { tone in Text(tone.title).tag(tone.rawValue) }
                    }
                    HStack {
                        Button("Прослушать") {
                            if let tone = AlarmTone(rawValue: toneKey) {
                                do { try preview.play(tone) } catch { message = error.localizedDescription }
                            }
                        }.disabled(AlarmTone(rawValue: toneKey) == nil || store.ringing != nil)
                        Spacer()
                        Button("Остановить") { preview.stop() }
                    }.buttonStyle(.borderless)
                    Picker("Отложить", selection: $snoozeMinutes) {
                        Text("Выключено").tag(0)
                        ForEach(SnoozeInterval.allCases, id: \.self) { value in Text(value.title).tag(value.rawValue) }
                    }
                    Text("Меняются только новые будильники. Мягкое пробуждение использует 20-секундный сигнал с плавным нарастанием амплитуды, а не изменяет системную громкость. Реальное воспроизведение требует проверки на iPhone.").font(.caption)
                    Toggle("Тактильная отдача", isOn: $haptics)
                }
                Section("G Sync — перенос настроек") {
                    Text("Файл профиля переносит звук, откладывание, план сна, подготовку, дорогу и тактильную отдачу. Не содержит будильников, ключей, событий или разрешений. Автоматической синхронизации нет.").font(.caption)
                    Button("Экспортировать профиль") {
                        do {
                            document = GBackupDocument(bytes: try GPreferences.profile.encode())
                            exportingProfile = true; exporting = true
                        } catch { message = error.localizedDescription }
                    }.disabled(exporting || importing || !store.canEdit)
                    Button("Импортировать профиль") { preview.stop(); importing = true }
                        .disabled(exporting || importing || !store.canEdit)
                    if let profile = pendingProfile {
                        LabeledContent("Сигнал", value: profile.alarmDefaults.tone?.title ?? "Системный")
                        LabeledContent("Отложить", value: profile.alarmDefaults.snooze?.title ?? "Выключено")
                        LabeledContent("Сон", value: "\(profile.sleepMinutes) мин")
                        LabeledContent("Подготовка ко сну", value: "\(profile.sleepPreparation) мин")
                        LabeledContent("Подготовка к событию", value: "\(profile.calendarPreparation) мин")
                        LabeledContent("Дорога", value: "\(profile.travelMinutes) мин")
                        LabeledContent("Тактильная отдача", value: profile.haptics ? "Вкл." : "Выкл.")
                        Button("Применить настройки") {
                            guard profileBaseline == GPreferences.profile else {
                                pendingProfile = nil; profileBaseline = nil; message = "Настройки изменились. Откройте профиль заново."; return
                            }
                            do {
                                try GPreferences.apply(profile)
                                pendingProfile = nil; profileBaseline = nil; message = "Настройки перенесены. Существующие будильники не изменены."
                            } catch { message = error.localizedDescription }
                        }.disabled(!store.canEdit)
                        Button("Отмена", role: .cancel) { pendingProfile = nil; profileBaseline = nil }
                    }
                }
                Section("Резервная копия") {
                    Button {
                        preview.stop(); exportKey = GBackupCrypto.newKey(); keySaved = false; message = nil
                    } label: { Label("Создать защищённую копию", systemImage: "square.and.arrow.up") }
                    .disabled(!store.canEdit || exporting)
                    if let exportKey {
                        Text("Ключ восстановления").font(.headline)
                        Text(phase == .active ? exportKey : "Ключ скрыт").font(.system(.footnote, design: .monospaced)).privacySensitive()
                        Button("Скопировать ключ") {
                            guard phase == .active else { return }
                            UIPasteboard.general.setItems([[UTType.utf8PlainText.identifier: exportKey]], options: [.localOnly: true, .expirationDate: Date().addingTimeInterval(120)])
                        }
                        Toggle("Я сохранил ключ отдельно", isOn: $keySaved)
                        Button("Сохранить зашифрованный файл") {
                            do {
                                let backup = try GAlarmBackup.decode(store.exportBackup())
                                document = GBackupDocument(bytes: try GBackupCrypto.seal(backup, keyText: exportKey))
                                exportingProfile = false; exporting = true
                            } catch { message = error.localizedDescription }
                        }.disabled(!keySaved || !store.canEdit || exporting)
                        Button("Отмена", role: .cancel) { self.exportKey = nil; keySaved = false }
                    }
                    Button { preview.stop(); importing = true } label: { Label("Открыть копию", systemImage: "square.and.arrow.down") }
                    .disabled(store.busy || store.archiveBlocked || store.ringing != nil)
                    Text("Новые копии защищены AES-256-GCM. Ключ генерируется случайно и не сохраняется приложением. Без него восстановление невозможно. Старые незашифрованные JSON поддерживаются только при импорте. Новые записи импортируются выключенными.").font(.caption)
                    if let encryptedImport {
                        SecureField("Ключ восстановления", text: $importKey).textInputAutocapitalization(.never).autocorrectionDisabled().privacySensitive()
                        Button("Расшифровать копию") {
                            do {
                                pending = try GBackupCrypto.open(encryptedImport, keyText: importKey)
                                self.encryptedImport = nil; importKey = ""; message = nil
                            } catch { message = error.localizedDescription; importKey = "" }
                        }.disabled(importKey.isEmpty || !store.canEdit)
                        Button("Отмена", role: .cancel) { self.encryptedImport = nil; importKey = "" }
                    }
                    if let pending {
                        LabeledContent("Записей в копии", value: String(pending.records.count))
                        Button("Импортировать выключенными") {
                            do {
                                let count = try store.importBackup(pending)
                                self.pending = nil; message = "Добавлено: \(count). Включите необходимые будильники вручную."
                            } catch { message = error.localizedDescription }
                        }.disabled(store.busy || store.archiveBlocked || store.ringing != nil)
                        Button("Отмена", role: .cancel) { self.pending = nil }
                    }
                }
                if let message { Section { Text(message).font(.footnote) } }
            }.navigationTitle("Настройки G")
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Закрыть") { dismiss() } } }
                .fileExporter(isPresented: $exporting, document: document, contentType: .json, defaultFilename: exportingProfile ? "G-profile" : "GAlarm-protected-backup") { result in
                    document = nil
                    switch result {
                    case .success:
                        if exportingProfile { message = "Профиль сохранён." }
                        else { message = "Защищённая копия сохранена."; exportKey = nil; keySaved = false }
                    case .failure(let error): message = error.localizedDescription
                    }
                }
                .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
                    pending = nil; pendingProfile = nil; profileBaseline = nil; encryptedImport = nil; importKey = ""
                    do {
                        let url = try result.get()
                        let access = url.startAccessingSecurityScopedResource()
                        defer { if access { url.stopAccessingSecurityScopedResource() } }
                        let handle = try FileHandle(forReadingFrom: url)
                        defer { try? handle.close() }
                        let data = try handle.read(upToCount: GProtectedBackup.maxBytes + 1) ?? Data()
                        guard data.count <= GProtectedBackup.maxBytes else { throw GAlarmBackup.Failure.tooLarge }
                        if let profile = try? GProfile.decode(data) { pendingProfile = profile; profileBaseline = GPreferences.profile }
                        else if (try? GProtectedBackup.decode(data)) != nil { encryptedImport = data }
                        else { pending = try GAlarmBackup.decode(data) }
                        message = nil
                    } catch { message = error.localizedDescription }
                }
                .onChange(of: toneKey) { _,_ in preview.stop() }
                .onChange(of: phase) { _, value in
                    if value != .active { preview.stop() }
                    if value == .background { importKey = ""; if !exporting { exportKey = nil; keySaved = false } }
                }
                .onChange(of: store.ringing?.id) { _, value in if value != nil { preview.stop() } }
                .onDisappear { preview.stop(); importKey = ""; exportKey = nil; keySaved = false; encryptedImport = nil; pending = nil; pendingProfile = nil; profileBaseline = nil }
        }
    }
}
