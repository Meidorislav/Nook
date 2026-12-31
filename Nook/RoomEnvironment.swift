import AppKit
import Combine

struct SkyClock: Codable, Equatable {
    enum Mode: String, CaseIterable, Codable { case live, fixed, demo }

    var mode: Mode = .live
    var minute = 480
    var speed = 360
    var anchor = Date()
    var preset: LightingPreset?
    var override: WeatherKind?
    var windy = false
    var paused = false
    var lightning = false

    mutating func select(_ preset: LightingPreset) {
        mode = .fixed
        self.preset = preset
        minute = preset == .morning ? 480 : preset == .sunset ? 1080 : 1320
        override = Atmosphere.preset(preset).weather
    }

    func date(at now: Date, calendar: Calendar) -> Date {
        guard mode != .live, let interval = calendar.dateInterval(of: .day, for: now),
              let fixed = calendar.date(bySettingHour: minute / 60, minute: minute % 60,
                                        second: 0, of: now) else { return now }
        if mode == .fixed { return fixed }
        let offset = fixed.timeIntervalSince(interval.start) + now.timeIntervalSince(anchor) * Double(speed)
        let elapsed = offset.truncatingRemainder(dividingBy: interval.duration)
        return interval.start.addingTimeInterval(elapsed < 0 ? elapsed + interval.duration : elapsed)
    }

    func sample(at date: Date, calendar: Calendar, reading: WeatherReading?) -> Atmosphere {
        var sky: Atmosphere
        if mode == .fixed, let preset {
            sky = .preset(preset)
        } else {
            sky = .solar(at: date, calendar: calendar, events: reading?.solarEvents(on: date))
        }
        sky.weather = override ?? reading?.kind ?? .clear
        sky.wind = windy ? 1 : (override == nil ? reading?.wind : nil) ?? (sky.weather == .storm ? 0.85 : 0.2)
        sky.cloud = override == nil ? reading?.cloud ?? 0 : sky.weather.cover
        return sky
    }
}

@MainActor
final class RoomEnvironment: ObservableObject {
    let weather = WeatherService()
    @Published var clock = SkyClock() { didSet { changed() } }
    var changed: () -> Void = {}
    private let seed = UInt64.random(in: 0...UInt64.max)
    private var seconds: TimeInterval = 0
    private var fixedSky: (clock: SkyClock, reading: WeatherReading?, zone: TimeZone,
                           day: DateInterval, sky: Atmosphere)?
    private(set) var motionPaused = false

    var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = weather.reading?.timeZone ?? .autoupdatingCurrent
        return calendar
    }

    func sample(at now: Date) -> Atmosphere {
        let reading = weather.reading
        if clock.mode == .fixed, let cached = fixedSky, cached.clock == clock,
           cached.reading == reading, cached.day.start <= now, now < cached.day.end,
           cached.zone == (reading?.timeZone ?? .current) {
            return cached.sky
        }
        let zone = calendar
        let sky = clock.sample(at: clock.date(at: now, calendar: zone), calendar: zone, reading: reading)
        if clock.mode == .fixed, let day = zone.dateInterval(of: .day, for: now) {
            fixedSky = (clock, reading, reading?.timeZone ?? .current, day, sky)
        } else {
            fixedSky = nil
        }
        return sky
    }

    func frame(delta: TimeInterval) -> (sky: Atmosphere, time: TimeInterval) {
        var sky = sample(at: Date())
        motionPaused = clock.paused || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        if !motionPaused {
            seconds += delta
            sky.effects(seconds: seconds, seed: seed, demo: clock.mode == .demo, lightning: clock.lightning)
        }
        return (sky, seconds)
    }
}
