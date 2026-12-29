import Foundation

enum WeatherKind: String, Codable, CaseIterable, Sendable {
    case clear, cloudy, overcast, rain, downpour, storm, snow, fog

    var title: String { rawValue.capitalized }

    var symbol: String {
        switch self {
        case .clear: "sun.max.fill"
        case .cloudy: "cloud.sun.fill"
        case .overcast: "cloud.fill"
        case .rain: "cloud.rain.fill"
        case .downpour: "cloud.heavyrain.fill"
        case .storm: "cloud.bolt.rain.fill"
        case .snow: "cloud.snow.fill"
        case .fog: "cloud.fog.fill"
        }
    }

    var cover: Float {
        switch self {
        case .clear: 0
        case .cloudy: 0.48
        case .rain, .snow: 0.82
        case .overcast, .downpour, .storm, .fog: 1
        }
    }
}

enum SkyEvent: CaseIterable, Sendable {
    case airplane, shootingStar, birds, fireworks, train, monitor
}

struct SolarEvents: Equatable, Sendable {
    let sunrise, sunset: Date
    let daylight: TimeInterval
    let isDay: Bool
}

struct Atmosphere: Equatable, Sendable {
    var day: Float = 1
    var gold: Float = 0
    var night: Float = 0
    var weather: WeatherKind = .clear
    var wind: Float = 0.1
    var cloud: Float = 0
    var flash: Float = 0
    var event: SkyEvent?
    var eventProgress: Float = 0
    var dusk = false
    var noon: Float = 0
    var deep: Float = 0
    var direction: Float = 0

    var phase: String {
        if gold > 0.35 { return dusk ? "Sunset" : "Dawn" }
        if night > 0.5 { return deep > 0.55 ? "Deep night" : dusk && deep < 0.12 ? "Evening" : "Night" }
        return noon > 0.5 || dusk ? "Day" : "Morning"
    }

    static func preset(_ preset: LightingPreset) -> Self {
        switch preset {
        case .morning: Self()
        case .sunset: Self(day: 0, gold: 1, dusk: true)
        case .rainyNight: Self(day: 0, night: 1, weather: .rain, wind: 0.3, cloud: 0.82)
        }
    }
}

extension Atmosphere {
    /// Measure from solar noon on a circular clock. The shorter arc limits
    /// twilight so even a brief polar sunrise has a well-defined maximum.
    static func solar(at date: Date, calendar: Calendar, events: SolarEvents?) -> Self {
        var span = 12.0
        var distance: Double
        if let events {
            if events.daylight <= 0 { return Self(day: 0, night: 1) }
            if events.daylight >= 86400 { return Self(noon: 0.6) }
            span = events.sunset.timeIntervalSince(events.sunrise) / 3600
            if span < 0 { span += 24 }
            guard span > 0, span < 24 else {
                return events.isDay ? Self() : Self(day: 0, night: 1)
            }
            distance = date.timeIntervalSince(events.sunrise) / 3600 - span / 2
        } else {
            // Without a location, anchor to 06:00 and 18:00 civil time.
            let parts = calendar.dateComponents([.hour, .minute, .second], from: date)
            let minutes = (parts.hour ?? 12) * 60 + (parts.minute ?? 0)
            distance = Double(minutes) / 60 + Double(parts.second ?? 0) / 3600 - 12
        }
        let offset = distance.remainder(dividingBy: 24)
        let margin = span / 2 - abs(offset)
        func smooth(_ x: Double) -> Float {
            let t = Float(min(1, max(0, x)))
            return t * t * (3 - 2 * t)
        }
        let day = smooth(margin / min(2, span / 2))
        let night = smooth(-margin / min(1.4, (24 - span) / 2))
        let noon = smooth(margin / (span / 2))
        let deep = smooth((-margin - 3.2) / 2.4)
        let direction = Float(offset / 12 + 0.5)
        return Self(day: day, gold: 1 - day - night, night: night,
                    dusk: offset > 0, noon: noon, deep: deep, direction: min(1, max(0, direction)))
    }

    /// One short visit per staggered interval. The event is a function of
    /// time, so reopening never plays a backlog or schedules a hidden timer.
    mutating func effects(seconds: TimeInterval, seed: UInt64, demo: Bool, lightning: Bool) {
        let interval: Double = demo ? 18 : 165
        let tick = UInt64(max(0, seconds) / interval)
        var hash = (tick &+ seed) &* 0x9E3779B97F4A7C15
        hash = (hash ^ (hash >> 29)) &* 0xBF58476D1CE4E5B9
        let start = interval * (0.12 + 0.39 * Double(hash % 1000) / 1000)
        let t = seconds.truncatingRemainder(dividingBy: interval) - start
        let visible = cloud < 0.7
        var choices: [SkyEvent] = [.monitor, .train]
        if visible {
            choices += night > 0.5 ? [.shootingStar, .fireworks, .airplane] : [.birds, .airplane]
        }
        let candidate = choices[Int((hash >> 32) % UInt64(choices.count))]
        let duration: Double = candidate == .shootingStar ? 1.8 : 8
        if (0..<duration).contains(t) {
            event = candidate
            eventProgress = Float(t / duration)
        }
        if weather == .storm && lightning {
            let age = seconds.truncatingRemainder(dividingBy: 17) - 5
            if age > 0 { flash = Float(min(1, age * 10) * exp(-age * 3.4)) }
        }
    }
}
