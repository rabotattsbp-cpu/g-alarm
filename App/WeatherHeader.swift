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
    private var lastAttempt: Date?
    private var retryBudget = GPerformance.RetryBudget()
    private var generation = UUID()
    private var geocoder: CLGeocoder?
    private var session: URLSession?
    private let key = "g.weather.place.v1"
    init() {
        if let data = UserDefaults.standard.data(forKey: key), let saved = try? JSONDecoder().decode(WeatherPlace.self, from: data), saved.valid { place = saved }
    }
    func select(_ query: String) async {
        guard !loading, UIApplication.shared.applicationState == .active else { return }
        guard let query = GWeatherTransport.cityQuery(query) else { error = "Введите короткое название города и страны."; return }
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
            place = next; report = nil; lastAttempt = nil; retryBudget.reset()
            UserDefaults.standard.set(try JSONEncoder().encode(next), forKey: key)
            try await fetch(next, token: token)
        } catch is CancellationError {} catch { if generation == token { self.error = "Погода недоступна. Будильники работают независимо." } }
    }
    func refresh(force: Bool = false) async {
        guard !loading, UIApplication.shared.applicationState == .active, let place else { return }
        let now = Date()
        guard GRefreshPolicy.shouldRefresh(now: now, previous: lastAttempt, lowPower: ProcessInfo.processInfo.isLowPowerModeEnabled, manual: force) else { return }
        guard force || retryBudget.allowsAutomaticRetry(at: ProcessInfo.processInfo.systemUptime) else { return }
        if !force, let report, report.isFresh(at: now), now.timeIntervalSince(report.current.observed) < 900, report.forecast == nil || report.forecast(at: now) != nil { return }
        let token = UUID(); generation = token
        loading = true; defer { if generation == token { loading = false } }; error = nil
        do { try await fetch(place, token: token) } catch is CancellationError {} catch {
            if generation == token {
                retryBudget.recordFailure(at: ProcessInfo.processInfo.systemUptime)
                self.error = "Погода недоступна. Будильники работают независимо."
            }
        }
    }
    private func ensureActive(_ token: UUID) throws {
        try Task.checkCancellation()
        guard generation == token, UIApplication.shared.applicationState == .active else { throw CancellationError() }
    }
    func suspend() {
        generation = UUID(); geocoder?.cancelGeocode(); geocoder = nil
        session?.invalidateAndCancel(); session = nil; loading = false
    }
    private func fetch(_ place: WeatherPlace, token: UUID) async throws {
        try ensureActive(token)
        lastAttempt = Date()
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
            data.append(byte)
        }
        try ensureActive(token)
        report = try WeatherReport.decode(data, place: place, now: Date())
        retryBudget.reset()
    }
    func forget() {
        suspend()
        place = nil; report = nil; lastAttempt = nil; error = nil; retryBudget.reset()
        UserDefaults.standard.removeObject(forKey: key)
    }
}
struct WeatherHeader: View {
    @ObservedObject var model: WeatherModel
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
                if model.place != nil { Button { Task { await model.refresh(force: true) } } label: { Image(systemName: "arrow.clockwise") }.accessibilityLabel("Обновить погоду").disabled(model.loading) }
            }.font(.subheadline)
            if expanded {
                TextField("Город, страна", text: $city).textFieldStyle(.roundedBorder).disabled(model.loading)
                Text("Введённый город ищется через геокодер Apple; приблизительные координаты передаются Open-Meteo. Не вводите домашний адрес. Геолокация телефона не нужна. Только личное использование.").font(.caption2).foregroundStyle(.secondary)
                Button("Выбрать город") { Task { await model.select(city) } }.disabled(model.loading || city.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                if model.place != nil { Button("Забыть город", role: .destructive) { model.forget() } }
            }
            if model.loading { ProgressView() }
            if let error = model.error { Text(error).font(.caption).foregroundStyle(.secondary) }
            Link("Open-Meteo · CC BY 4.0", destination: URL(string: "https://open-meteo.com/")!).font(.caption2)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}
