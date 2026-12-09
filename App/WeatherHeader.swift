import SwiftUI
import CoreLocation
import Foundation

/// Optional foreground requests only. No WeatherKit entitlement, account, or paid API.
struct WeatherHeader: View {
    private struct Snapshot { let city: String; let current: PersonalWeather }
    @State private var city = ""
    @State private var snapshot: Snapshot?
    @State private var loading = false
    @State private var error: String?
    @State private var expanded = false
    @State private var lastAttempt: Date?
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            TimelineView(.periodic(from: .now, by: 60)) { context in
                if let snapshot, WeatherFreshness.isFresh(observed: snapshot.current.observed, now: context.date) {
                    HStack { Image(systemName: snapshot.current.symbol).foregroundStyle(.blue); Text("\(snapshot.current.temperature.formatted(.number.precision(.fractionLength(0))))°C"); Text(snapshot.city).lineLimit(1) }
                    Text(snapshot.current.description).font(.caption)
                    Link("Данные: Open-Meteo.com (CC BY 4.0)", destination: URL(string: "https://open-meteo.com/")!).font(.caption2)
                    Text("Время данных: \(snapshot.current.observed.formatted(date: .omitted, time: .shortened))").font(.caption2).foregroundStyle(.secondary)
                } else { Text("Погода не загружена или устарела").font(.caption).foregroundStyle(.secondary) }
            }
            Button { expanded.toggle() } label: { Label("Погода", systemImage: "cloud.sun") }.font(.caption).disabled(loading)
            if expanded {
                TextField("Город, страна", text: $city).textFieldStyle(.roundedBorder).disabled(loading)
                Text("Только для личного использования. По запросу город передаётся Apple для поиска, координаты города — Open-Meteo для погоды. Местоположение телефона не запрашивается.").font(.caption2).foregroundStyle(.secondary)
                Button(loading ? "Загрузка…" : "Обновить погоду") { Task { await load() } }.disabled(loading || city.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                if let error { Text(error).font(.caption).foregroundStyle(.secondary) }
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
    @MainActor private func load() async {
        guard !loading else { return }
        if let lastAttempt, Date().timeIntervalSince(lastAttempt) < 60 { error = "Повторите через минуту."; return }
        lastAttempt = Date(); loading = true; defer { loading = false }; snapshot = nil; error = nil
        do {
            let matches = try await CLGeocoder().geocodeAddressString(city.trimmingCharacters(in: .whitespacesAndNewlines))
            guard matches.count == 1, let place = matches.first, let location = place.location, let locality = place.locality, let country = place.country else { error = "Уточните город и страну."; return }
            let url = try PersonalWeather.url(latitude: location.coordinate.latitude, longitude: location.coordinate.longitude)
            var request = URLRequest(url: url); request.timeoutInterval = 15
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { throw PersonalWeatherError.invalidResponse }
            snapshot = Snapshot(city: "\(locality), \(country)", current: try PersonalWeather.decode(data, now: Date()))
        } catch { self.error = "Погода недоступна. Будильники работают независимо." }
    }
}
