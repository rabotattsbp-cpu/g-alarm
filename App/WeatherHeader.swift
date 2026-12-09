import SwiftUI
import CoreLocation
import Foundation
import UIKit

private final class GWeatherNoRedirect: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

/// A city is retained only after explicit selection. Refresh is foreground-only.
@MainActor final class WeatherModel: ObservableObject {
    @Published private(set) var report: WeatherReport?
    @Published private(set) var place: WeatherPlace?
    @Published private(set) var loading = false
    @Published private(set) var error: String?
    private weak var store: AlarmStore?
    private var forecastBudget = GPerformance.RequestBudget()
    private var selectionBudget = GPerformance.RequestBudget()
    private var allowed: Bool {
        guard let store else { return false }
        return GPerformance.allowsOptionalRequest(foreground: UIApplication.shared.applicationState == .active,
            busy: store.busy || store.responseBusy, criticalActivity: store.ringing != nil, archiveBlocked: store.archiveBlocked)
    }
    private var automaticInterval: TimeInterval {
        ProcessInfo.processInfo.isLowPowerModeEnabled ? 900 : 300
    }
    private var generation = UUID()
    private var geocoder: CLGeocoder?
    private var session: URLSession?
    private let key = "g.weather.place.v1"
    init(store: AlarmStore) {
        self.store = store
        if let data = UserDefaults.standard.data(forKey: key), let saved = try? JSONDecoder().decode(WeatherPlace.self, from: data), saved.valid { place = saved }
    }
    func select(_ query: String) async {
        guard !loading, allowed, !Task.isCancelled else { return }
        guard let query = GWeatherTransport.cityQuery(query) else { error = "Введите короткое название города и страны."; return }
        guard selectionBudget.begin(at: ProcessInfo.processInfo.systemUptime, automaticInterval: automaticInterval,
                                    manual: true, allowed: allowed) else {
            error = "Повторите выбор города через 30 секунд."; return
        }
        let token = UUID(); generation = token
        loading = true; defer { if generation == token { loading = false; geocoder = nil } }; error = nil
        do {
            let lookup = CLGeocoder(); geocoder = lookup
            let matches = try await lookup.geocodeAddressString(query)
            try ensureActive(token)
            guard matches.count == 1, let p = matches.first, let location = p.location, let city = p.locality, let country = p.country else { error = "Уточните город и страну."; return }
            // Round coordinates to a coarse grid; users must enter only city names.
            let next = WeatherPlace(name: "\(city), \(country)", latitude: (location.coordinate.latitude * 100).rounded() / 100, longitude: (location.coordinate.longitude * 100).rounded() / 100)
            guard next.valid else { throw PersonalWeatherError.invalidCoordinates }
            let encoded = try JSONEncoder().encode(next)
            if place != next { forecastBudget.reset(); report = nil }
            place = next
            UserDefaults.standard.set(encoded, forKey: key)
            try await requestForecast(next, token: token, manual: true)
        } catch is CancellationError {} catch {
            if generation == token && allowed && !Task.isCancelled { self.error = "Погода недоступна. Будильники работают независимо." }
        }
    }
    func refresh(force: Bool = false) async {
        guard !loading, allowed, !Task.isCancelled, let place else { return }
        let now = Date()
        if !force, let report, report.isFresh(at: now), now.timeIntervalSince(report.current.observed) < 900,
           report.forecast == nil || report.forecast(at: now) != nil { return }
        let token = UUID(); generation = token
        loading = true; defer { if generation == token { loading = false } }
        do { try await requestForecast(place, token: token, manual: force) }
        catch is CancellationError {} catch {
            if generation == token && allowed && !Task.isCancelled { self.error = "Погода недоступна. Будильники работают независимо." }
        }
    }

    /// The same budget applies to initial, manual and automatic forecast loads.
    private func requestForecast(_ place: WeatherPlace, token: UUID, manual: Bool) async throws {
        try ensureActive(token)
        guard forecastBudget.begin(at: ProcessInfo.processInfo.systemUptime, automaticInterval: automaticInterval,
                                   manual: manual, allowed: allowed) else { return }
        error = nil
        do {
            try await fetch(place, token: token)
            forecastBudget.success()
        } catch {
            // Cancellation and an obsolete city must not charge the new request.
            if generation == token && allowed && !Task.isCancelled && !(error is CancellationError)
                && (error as? URLError)?.code != .cancelled {
                forecastBudget.failure(at: ProcessInfo.processInfo.systemUptime)
            }
            throw error
        }
    }
    private func ensureActive(_ token: UUID) throws {
        try Task.checkCancellation()
        guard generation == token, allowed else { throw CancellationError() }
    }
    func suspend() {
        generation = UUID(); geocoder?.cancelGeocode(); geocoder = nil
        session?.invalidateAndCancel(); session = nil; loading = false
    }
    private func fetch(_ place: WeatherPlace, token: UUID) async throws {
        try ensureActive(token)
        let url = try PersonalWeather.url(latitude: (place.latitude * 100).rounded() / 100, longitude: (place.longitude * 100).rounded() / 100)
        guard GWeatherTransport.accepts(url: url) else { throw PersonalWeatherError.invalidResponse }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 15; configuration.timeoutIntervalForResource = 20
        configuration.urlCache = nil; configuration.httpCookieStorage = nil; configuration.urlCredentialStorage = nil
        configuration.httpShouldSetCookies = false; configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        let client = URLSession(configuration: configuration, delegate: GWeatherNoRedirect(), delegateQueue: nil)
        session = client
        defer { client.invalidateAndCancel(); if generation == token { session = nil } }
        var request = URLRequest(url: url); request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (bytes, response) = try await client.bytes(for: request)
        guard let http = response as? HTTPURLResponse,
              GWeatherTransport.acceptsResponse(url: http.url, status: http.statusCode, mime: http.mimeType, length: http.expectedContentLength) else { throw PersonalWeatherError.invalidResponse }
        var data = Data(); data.reserveCapacity(4096)
        for try await byte in bytes {
            guard data.count < GWeatherTransport.maxBytes else { throw PersonalWeatherError.invalidResponse }
            // Avoid checking lifecycle for every byte; still abort bounded transfers promptly.
            if data.count.isMultiple(of: 4096) { try ensureActive(token) }
            data.append(byte)
        }
        try ensureActive(token)
        report = try WeatherReport.decode(data, place: place, now: Date())
    }
    func forget() {
        suspend()
        place = nil; report = nil; error = nil; forecastBudget.reset()
        UserDefaults.standard.removeObject(forKey: key)
    }
}
struct WeatherHeader: View {
    @ObservedObject var model: WeatherModel
    let optionalAllowed: Bool
    @State private var city = ""
    @State private var expanded = false
    private func solarTime(_ date: Date, zone: TimeZone) -> String { let f = DateFormatter(); f.locale = Locale(identifier: "ru_RU"); f.timeZone = zone; f.dateFormat = "HH:mm"; return f.string(from: date) }
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            TimelineView(.periodic(from: .now, by: 60)) { context in
                if let report = model.report, report.isFresh(at: context.date) {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(report.place.name).font(.subheadline)
                            Text("\(Int(report.current.temperature.rounded()))°").font(.system(.largeTitle, design: .rounded).weight(.light)).monospacedDigit()
                            Text(report.current.description).font(.caption)
                        }
                        Spacer()
                        Image(systemName: report.current.symbol).font(.largeTitle).foregroundStyle(.cyan).accessibilityHidden(true)
                    }
                    if let day = report.forecast(at: context.date) {
                        Text("Мин. \(Int(day.minimum.rounded()))° · Макс. \(Int(day.maximum.rounded()))°").font(.subheadline)
                        if let chance = day.precipitationChance { Label("Осадки до \(chance)%", systemImage: "drop").font(.caption) }
                        HStack {
                            if let rise = day.sunrise { Label(solarTime(rise, zone: day.timezone), systemImage: "sunrise") }
                            if let set = day.sunset { Label(solarTime(set, zone: day.timezone), systemImage: "sunset") }
                        }.font(.caption)
                    }
                    Text("Данные на \(report.current.observed.formatted(date: .omitted, time: .shortened))").font(.caption2).foregroundStyle(.secondary)
                } else { Text(model.place?.name ?? "Выберите город").font(.subheadline); Text("Нет свежих данных").font(.caption).foregroundStyle(.secondary) }
            }
            HStack {
                Button(expanded ? "Свернуть" : "Настроить погоду") { expanded.toggle() }
                Spacer()
                if model.place != nil { Button { Task { await model.refresh(force: true) } } label: { Image(systemName: "arrow.clockwise") }.accessibilityLabel("Обновить погоду").disabled(model.loading || !optionalAllowed) }
            }.font(.subheadline)
            if expanded {
                TextField("Город, страна", text: $city).textFieldStyle(.roundedBorder).disabled(model.loading)
                Text("Введённый город ищется через геокодер Apple; приблизительные координаты передаются Open-Meteo. Не вводите домашний адрес. Геолокация телефона не нужна. Только личное использование.").font(.caption2).foregroundStyle(.secondary)
                Button("Выбрать город") { Task { await model.select(city) } }.disabled(model.loading || !optionalAllowed || city.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                if model.place != nil { Button("Забыть город", role: .destructive) { model.forget() } }
            }
            if model.loading { ProgressView() }
            if let error = model.error { Text(error).font(.caption).foregroundStyle(.secondary) }
            Link("Open-Meteo · CC BY 4.0", destination: URL(string: "https://open-meteo.com/")!).font(.caption2)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}
