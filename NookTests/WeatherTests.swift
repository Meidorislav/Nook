import CoreLocation
import Foundation
import Testing
@testable import Nook

struct WeatherTests {
    private static let forecast = """
    {
      "timezone": "Asia/Tokyo",
      "current": {
        "temperature_2m": 22.5, "weather_code": 63, "is_day": 0,
        "wind_speed_10m": 25, "cloud_cover": 80
      },
      "daily": {
        "time": [1798556400, 1798642800], "sunrise": [1798581026, 1798667439],
        "sunset": [1798616199, 1798702642], "daylight_duration": [35163, 35192]
      }
    }
    """
    private static let city = """
    {"results":[{"name":"Tokyo","admin1":"Tokyo","country":"Japan","latitude":35.6895,"longitude":139.69171}]}
    """

    @Test func conditionsKeepWindSeparateAndHandleUnknownCodes() {
        let cases: [(Int, WeatherKind)] = [(0, .clear), (2, .cloudy), (3, .overcast), (48, .fog),
                                           (63, .rain), (82, .downpour), (85, .snow), (97, .storm)]
        for (code, weather) in cases {
            #expect(WeatherReading.conditions(code: code, cloud: 0.6) == weather)
        }
        #expect(WeatherReading.conditions(code: 123, cloud: 0.94) == .overcast)
        #expect(WeatherReading.conditions(code: -1, cloud: 0.1) == .clear)
    }

    @Test func missingObservationAndLocationErrorsKeepInvalidDataOut() {
        let incomplete = Self.forecast.replacingOccurrences(of: "22.5", with: "null")
        #expect(throws: (any Error).self) { try WeatherReading(data: Data(incomplete.utf8), fetchedAt: .now) }
        #expect(WeatherPlace(name: "Unknown", latitude: .nan, longitude: 10) == nil)
        #expect(WeatherPlace(name: "Unknown", latitude: 16, longitude: 181) == nil)
    }

    @Test func queryAndRoundedForecastHaveSeparatePayloads() throws {
        let name = "São Paulo & Toronto"
        let query = OpenMeteo.searchURL(name)
        let parameters = try #require(URLComponents(url: query, resolvingAgainstBaseURL: false)?.queryItems)
        #expect(parameters.first(where: { $0.name == "name" })?.value == name)
        #expect(!parameters.contains { $0.name == "latitude" })
        let place = try #require(OpenMeteo.places(from: Data(Self.city.utf8)).first)
        #expect(place.name == "Tokyo, Japan")
        #expect(place.latitude == 35.69 && place.longitude == 139.69)
        let weather = OpenMeteo.forecastURL(place).absoluteString
        #expect(weather.contains("latitude=35.69&longitude=139.69&"))
        #expect(!weather.contains("Tokyo"))
        #expect(weather.contains("timeformat=unixtime"))
    }

    @Test func localDaysAndPolarMidnightArePreserved() throws {
        let start = Date(timeIntervalSince1970: 1798556400)
        let sample = try WeatherReading(data: Data(Self.forecast.utf8), fetchedAt: start)
        #expect(sample.kind == .rain && sample.temperature == 22.5)
        #expect(sample.timeZone.identifier == "Asia/Tokyo")
        #expect(sample.wind == 0.5 && sample.cloud == 0.8)
        #expect(sample.solarEvents(on: start)?.daylight == 35163)
        #expect(sample.solarEvents(on: start.addingTimeInterval(86399))?.sunrise.timeIntervalSince1970 == 1798581026)
        #expect(sample.solarEvents(on: start.addingTimeInterval(86400))?.daylight == 35192)
        #expect(sample.solarEvents(on: start.addingTimeInterval(-1)) == nil)
        let polar = Self.forecast.replacingOccurrences(of: "1798581026", with: "1798556400")
            .replacingOccurrences(of: "1798616199", with: "1798556400")
            .replacingOccurrences(of: "35163", with: "0")
        let midnight = try WeatherReading(data: Data(polar.utf8), fetchedAt: start)
        let events = try #require(midnight.solarEvents(on: start))
        #expect(events.sunrise == events.sunset)
        #expect(events.daylight == 0 && !events.isDay)
    }

    @MainActor @Test func accessCanBeDeniedWithoutPromptingDuringTests() {
        #expect(LocationFix.allowed(.notDetermined) == nil)
        #expect(LocationFix.allowed(.denied) == false)
        #expect(LocationFix.allowed(.restricted) == false)
        #expect(LocationFix.allowed(.authorizedAlways) == true)
    }

    @Test func solarDaysCoverTheExtraHourWhenDaylightSavingEnds() throws {
        // Los Angeles returns from UTC−7 to UTC−8 on November 1, 2026.
        // The second daily timestamp still uses the first day's offset.
        let payload = Self.forecast
            .replacingOccurrences(of: "Asia/Tokyo", with: "America/Los_Angeles")
            .replacingOccurrences(of: "1798556400, 1798642800", with: "1793516400, 1793602800")
            .replacingOccurrences(of: "1798581026, 1798667439", with: "1793543400, 1793629800")
            .replacingOccurrences(of: "1798616199, 1798702642", with: "1793581200, 1793667600")
        let sample = try WeatherReading(data: Data(payload.utf8), fetchedAt: .now)
        let midnight = Date(timeIntervalSince1970: 1793606400)
        #expect(sample.solarEvents(on: midnight.addingTimeInterval(-1))?.daylight == 35163)
        #expect(sample.solarEvents(on: midnight)?.daylight == 35192)
    }

    @MainActor private func settle(_ service: WeatherService) async throws {
        for _ in 0..<100 {
            if !service.updating && !service.searching { return }
            try await Task.sleep(for: .milliseconds(5))
        }
        Issue.record("Weather task failed to settle")
    }

    @MainActor @Test func cacheIsPerPlaceAndRefreshIsVisibleOnly() async throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        var date = Date()
        var requests = 0
        let service = WeatherService(defaults: defaults, now: { date }) { url in
            requests += 1
            if url.host == "geocoding-api.open-meteo.com" { return Data(Self.city.utf8) }
            guard requests == 2 else { throw URLError(.notConnectedToInternet) }
            return Data(Self.forecast.utf8)
        }
        defer { service.setActive(false) }
        service.setActive(true)
        #expect(service.locationName == nil && requests == 0)
        service.find("Tokyo")
        try await settle(service)
        let tokyo = try #require(service.matches.first)
        service.select(tokyo)
        service.refreshIfNeeded()
        try await settle(service)
        #expect(requests == 2 && service.reading?.kind == .rain)
        service.setActive(false)
        date.addTimeInterval(3600)
        service.refreshIfNeeded()
        #expect(!service.updating && requests == 2)
        service.setActive(true)
        try await settle(service)
        #expect(requests == 3 && service.reading?.isStale(at: date) == true)
        #expect(service.status?.contains("Cached") == true)
        service.setActive(false)
        service.setActive(true)
        #expect(!service.updating && requests == 3)
        date.addTimeInterval(61)
        service.refreshIfNeeded()
        try await settle(service)
        #expect(requests == 4)
        let restored = WeatherService(defaults: defaults)
        #expect(restored.locationName == tokyo.name && restored.reading == service.reading)
        let other = try #require(WeatherPlace(name: "Paris", latitude: 48.86, longitude: 2.35))
        service.select(other)
        try await settle(service)
        #expect(service.reading == nil && service.status != nil)
        service.select(tokyo)
        #expect(service.reading?.kind == .rain)
        service.select(nil)
        #expect(service.status == nil && service.reading == nil)
        #expect(WeatherService(defaults: defaults).locationName == nil)
    }

    @MainActor @Test func lateCompletionAfterHidingCannotPublish() async throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        var pending: CheckedContinuation<Data, Never>?
        let service = WeatherService(defaults: defaults, fetch: { _ in
            await withCheckedContinuation { pending = $0 }
        })
        let place = try #require(WeatherPlace(name: "Oslo", latitude: 59.9, longitude: 10.7))
        service.setActive(true)
        service.select(place)
        for _ in 0..<100 where pending == nil { try await Task.sleep(for: .milliseconds(5)) }
        let continuation = try #require(pending)
        service.setActive(false)
        continuation.resume(returning: Data(Self.forecast.utf8))
        try await Task.sleep(for: .milliseconds(20))
        #expect(!service.updating && service.reading == nil)
        #expect(WeatherService(defaults: defaults).reading == nil)
    }
}
