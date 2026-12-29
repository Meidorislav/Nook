import Foundation

/// A weather location is quantized before it reaches either the network or storage.
struct WeatherPlace: Codable, Equatable, Sendable {
    let name: String
    let latitude, longitude: Double

    init?(name: String, latitude: Double, longitude: Double) {
        guard !name.isEmpty, (-90...90).contains(latitude), (-180...180).contains(longitude) else { return nil }
        self.name = name
        self.latitude = (latitude * 100).rounded() / 100
        self.longitude = (longitude * 100).rounded() / 100
    }

    var cacheKey: String { "\(latitude),\(longitude)" }
}

struct WeatherReading: Codable, Equatable, Sendable {
    static let lifetime: TimeInterval = 30 * 60

    let fetchedAt: Date
    let temperature: Double
    let kind: WeatherKind
    let cloud, wind: Float
    let timeZone: TimeZone
    private let isDay: Bool
    private let days: [Day]

    private struct Day: Codable, Equatable {
        let start, sunrise, sunset: Date
        let daylight: TimeInterval
    }

    func isStale(at date: Date) -> Bool {
        !(0..<Self.lifetime).contains(date.timeIntervalSince(fetchedAt))
    }

    func solarEvents(on date: Date) -> SolarEvents? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        // The provider uses the request's UTC offset even across a DST
        // transition. The middle of each day still identifies the local date.
        guard let day = days.first(where: {
            calendar.isDate($0.start.addingTimeInterval(12 * 3600), inSameDayAs: date)
        }) else { return nil }
        return SolarEvents(sunrise: day.sunrise, sunset: day.sunset, daylight: day.daylight, isDay: isDay)
    }

    static func conditions(code: Int, cloud: Float) -> WeatherKind {
        switch code {
        case 0, 1: .clear
        case 2: .cloudy
        case 3: .overcast
        case 45, 48: .fog
        case 51, 53, 55, 56, 57, 61, 63, 66, 80, 81: .rain
        case 65, 67, 82: .downpour
        case 71, 73, 75, 77, 85, 86: .snow
        case 95, 96, 97, 99: .storm
        default: cloud >= 0.8 ? .overcast : cloud >= 0.2 ? .cloudy : .clear
        }
    }

    init(data: Data, fetchedAt: Date) throws {
        struct Forecast: Decodable {
            struct Current: Decodable {
                let temperature_2m: Double
                let weather_code, is_day: Int
                let wind_speed_10m, cloud_cover: Float
            }
            struct Daily: Decodable {
                let time: [Date]
                let sunrise, sunset: [Date?]
                let daylight_duration: [TimeInterval?]
            }
            let timezone: String
            let current: Current
            let daily: Daily?
        }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        let result = try decoder.decode(Forecast.self, from: data)
        let current = result.current
        guard let zone = TimeZone(identifier: result.timezone),
              (0...100).contains(current.cloud_cover), current.wind_speed_10m >= 0,
              (0...1).contains(current.is_day), (-130...80).contains(current.temperature_2m)
        else { throw URLError(.cannotParseResponse) }
        self.fetchedAt = fetchedAt
        timeZone = zone
        temperature = current.temperature_2m
        cloud = current.cloud_cover / 100
        wind = min(1, current.wind_speed_10m / 50)
        isDay = current.is_day == 1
        kind = Self.conditions(code: current.weather_code, cloud: cloud)

        var valid: [Day] = []
        if let daily = result.daily {
            for i in daily.time.indices {
                guard daily.daylight_duration.indices.contains(i), daily.sunrise.indices.contains(i),
                      daily.sunset.indices.contains(i), let duration = daily.daylight_duration[i],
                      (0...86400).contains(duration) else { continue }
                let start = daily.time[i]
                let polar = duration == 0 || duration == 86400
                guard let rise = daily.sunrise[i] ?? (polar ? start : nil),
                      let set = daily.sunset[i] ?? (polar ? start : nil) else { continue }
                valid.append(Day(start: start, sunrise: rise, sunset: set, daylight: duration))
            }
        }
        days = valid
    }
}

enum OpenMeteo {
    private static let session = URLSession(configuration: .ephemeral)

    static func forecastURL(_ place: WeatherPlace) -> URL {
        URL(string: "https://api.open-meteo.com/v1/forecast")!.appending(queryItems: [
            .init(name: "latitude", value: String(place.latitude)),
            .init(name: "longitude", value: String(place.longitude)),
            .init(name: "current", value: "temperature_2m,weather_code,wind_speed_10m,cloud_cover,is_day"),
            .init(name: "daily", value: "sunrise,sunset,daylight_duration"),
            .init(name: "timezone", value: "auto"), .init(name: "forecast_days", value: "3"),
            .init(name: "timeformat", value: "unixtime")
        ])
    }

    static func searchURL(_ query: String) -> URL {
        URL(string: "https://geocoding-api.open-meteo.com/v1/search")!.appending(queryItems: [
            .init(name: "name", value: query), .init(name: "count", value: "5"), .init(name: "language", value: "en")
        ])
    }

    static func places(from data: Data) throws -> [WeatherPlace] {
        struct Results: Decodable {
            struct Place: Decodable {
                let name: String
                let admin1, country: String?
                let latitude, longitude: Double
            }
            let results: [Place]?
        }
        let response = try JSONDecoder().decode(Results.self, from: data)
        return (response.results ?? []).compactMap { place in
            let region = place.admin1 == place.name ? nil : place.admin1
            let name = [place.name, region, place.country].compactMap { $0 }.joined(separator: ", ")
            return WeatherPlace(name: name, latitude: place.latitude, longitude: place.longitude)
        }
    }

    static func fetch(_ url: URL) async throws -> Data {
        let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 12)
        let (data, response) = try await session.data(for: request)
        guard let response = response as? HTTPURLResponse, response.statusCode == 200 else {
            throw URLError(.badServerResponse)
        }
        return data
    }
}
