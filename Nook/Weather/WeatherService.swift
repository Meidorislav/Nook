import Foundation
import Combine

@MainActor
final class WeatherService: ObservableObject {
    @Published private(set) var reading: WeatherReading?
    @Published private(set) var locationName: String?
    @Published private(set) var updating = false
    @Published private(set) var searching = false
    @Published private(set) var matches: [WeatherPlace] = []
    @Published private(set) var lookupMessage: String?
    @Published private var failed = false

    private struct Store: Codable {
        var selection: WeatherPlace?
        var readings: [String: WeatherReading] = [:]
    }

    private let defaults: UserDefaults
    private let key = "Nook.weather.v1"
    private var store: Store
    private let fetch: (URL) async throws -> Data
    private let now: () -> Date
    private var active = false
    private var retryAt: Date?
    private var backoff: TimeInterval = 60
    private var update: Task<Void, Never>?
    private var timer: Task<Void, Never>?
    private var search: Task<Void, Never>?
    private var fix: LocationFix?
    var locating: Bool { fix != nil }

    init(defaults: UserDefaults = .standard, now: @escaping () -> Date = Date.init,
         fetch: @escaping (URL) async throws -> Data = OpenMeteo.fetch) {
        self.defaults = defaults
        self.now = now
        self.fetch = fetch
        store = defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(Store.self, from: $0) } ?? Store()
        if let place = store.selection,
           let rounded = WeatherPlace(name: place.name, latitude: place.latitude, longitude: place.longitude) {
            store.selection = rounded
            locationName = rounded.name
            reading = store.readings[rounded.cacheKey]
        } else {
            store.selection = nil
        }
    }

    var status: String? {
        guard locationName != nil else { return nil }
        guard let reading else {
            return failed ? "Weather unavailable. Retrying automatically." : "Getting weather…"
        }
        let date = now()
        guard failed || reading.isStale(at: date) else { return nil }
        let age = reading.fetchedAt.formatted(.relative(presentation: .named))
        return "Cached weather from \(age)."
    }

    func setActive(_ active: Bool) {
        guard self.active != active else { return }
        self.active = active
        if active {
            refreshIfNeeded()
        } else {
            stopUpdates()
            cancelLookup()
        }
    }

    private func stopUpdates() {
        update?.cancel()
        timer?.cancel()
        update = nil
        timer = nil
        updating = false
    }

    func select(_ place: WeatherPlace?) {
        cancelLookup()
        stopUpdates()
        failed = false
        retryAt = nil
        backoff = 60
        store.selection = place
        locationName = place?.name
        reading = place.flatMap { store.readings[$0.cacheKey] }
        if place == nil {
            store = Store()
            defaults.removeObject(forKey: key)
        } else {
            persist()
            refreshIfNeeded()
        }
    }

    private func persist() {
        // Keep a small set of recent destinations. Going offline clears all of them.
        while store.readings.count > 8,
              let oldest = store.readings.min(by: { $0.value.fetchedAt < $1.value.fetchedAt }) {
            store.readings.removeValue(forKey: oldest.key)
        }
        if let data = try? JSONEncoder().encode(store) { defaults.set(data, forKey: key) }
    }

    private func wake(after seconds: TimeInterval) {
        timer?.cancel()
        timer = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(seconds)) }
            catch { return }
            self?.refreshIfNeeded()
        }
    }

    func refreshIfNeeded() {
        guard active, let place = store.selection, update == nil else { return }
        let date = now()
        if let retryAt, date < retryAt {
            wake(after: min(WeatherReading.lifetime, retryAt.timeIntervalSince(date)))
            return
        }
        if let reading, !reading.isStale(at: date) {
            wake(after: WeatherReading.lifetime - date.timeIntervalSince(reading.fetchedAt))
            return
        }
        updating = true
        update = Task { [weak self, fetch] in
            do {
                try Task.checkCancellation()
                let data = try await fetch(OpenMeteo.forecastURL(place))
                guard !Task.isCancelled, let self else { return }
                let sample = try WeatherReading(data: data, fetchedAt: self.now())
                self.store.readings[place.cacheKey] = sample
                self.persist()
                self.failed = false
                self.retryAt = nil
                self.backoff = 60
                self.reading = sample
                self.wake(after: WeatherReading.lifetime)
            } catch {
                guard !Task.isCancelled, let self else { return }
                self.failed = true
                self.retryAt = self.now().addingTimeInterval(self.backoff)
                self.wake(after: self.backoff)
                self.backoff = min(WeatherReading.lifetime, self.backoff * 2)
            }
            self?.updating = false
            self?.update = nil
        }
    }

    func cancelLookup() {
        search?.cancel()
        search = nil
        fix?.cancel()
        fix = nil
        searching = false
        matches = []
        lookupMessage = nil
    }

    func find(_ text: String) {
        cancelLookup()
        let query = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard active, query.count >= 2 else { return }
        searching = true
        search = Task { [weak self, fetch] in
            do {
                try Task.checkCancellation()
                let data = try await fetch(OpenMeteo.searchURL(query))
                guard !Task.isCancelled, let self else { return }
                self.matches = try OpenMeteo.places(from: data)
                if self.matches.isEmpty { self.lookupMessage = "No cities found. Try a different name." }
            } catch {
                guard !Task.isCancelled else { return }
                self?.lookupMessage = "City search is unavailable. Try again later."
            }
            self?.searching = false
            self?.search = nil
        }
    }

    func useLocation() {
        guard active else { return }
        cancelLookup()
        guard Bundle.main.object(forInfoDictionaryKey: "NSLocationUsageDescription") != nil else {
            lookupMessage = "Open Nook.app to use your location, or search for a city."
            return
        }
        searching = true
        fix = LocationFix { [weak self] place in
            guard let self else { return }
            self.cancelLookup()
            if let place {
                self.select(place)
            } else {
                self.lookupMessage = "Location unavailable. Search for a city instead."
            }
        }
        fix?.request()
    }
}
