import Foundation
import Testing
@testable import Nook

struct AtmosphereTests {
    private var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }

    private let start = Date(timeIntervalSince1970: 0)

    @Test func continuousLocalDayAndSevenPhases() {
        var phases = Set<String>()
        var last: Atmosphere?
        for minute in 0...1440 {
            let time = start.addingTimeInterval(Double(minute) * 60)
            let sky = Atmosphere.solar(at: time, calendar: utc, events: nil)
            phases.insert(sky.phase)
            #expect(abs(sky.day + sky.gold + sky.night - 1) < 0.0001)
            if let last {
                #expect(abs(last.gold - sky.gold) < 0.02)
                #expect(abs(last.deep - sky.deep) < 0.02)
            }
            last = sky
        }
        #expect(phases == ["Dawn", "Morning", "Day", "Sunset", "Evening", "Night", "Deep night"])
    }

    @Test func polarExtremesAndSeasons() {
        func sample(_ hour: Double, _ rise: Double, _ set: Double, duration: Double? = nil, isDay: Bool = false) -> Atmosphere {
            let events = SolarEvents(sunrise: start.addingTimeInterval(3600 * rise),
                                     sunset: start.addingTimeInterval(3600 * set),
                                     daylight: duration ?? ((set - rise) * 3600), isDay: isDay)
            return .solar(at: start.addingTimeInterval(3600 * hour), calendar: utc, events: events)
        }
        #expect(sample(7, 4, 20).day == 1)
        #expect(sample(7, 9, 15).night == 1)
        #expect(sample(0, 0, 0, duration: 86400).day == 1)
        #expect(sample(12, 0, 0).night == 1)
        #expect(sample(12, 0, 0, duration: 1800, isDay: true).day == 1)
        #expect(sample(12, 11.99, 12.01).day == 1)
        #expect(sample(0, 0.01, 23.99).night == 1)
        #expect(sample(0, 20, 4, duration: 28800).day == 1)
    }

    @Test func demoTraversesBothDSTChangesAndLongSleep() throws {
        var local = utc
        local.timeZone = try #require(TimeZone(identifier: "America/New_York"))
        for (month, day, hours) in [(3, 8, 23), (11, 1, 25)] {
            let midnight = try #require(local.date(from: DateComponents(year: 2026, month: month, day: day)))
            let clock = SkyClock(mode: .demo, minute: 0, anchor: midnight)
            let after = clock.date(at: midnight.addingTimeInterval(20), calendar: local)
            #expect(local.component(.hour, from: after) == (month == 3 ? 3 : 1))
            #expect(clock.date(at: midnight.addingTimeInterval(Double(hours * 10)), calendar: local) == midnight)
            let later = midnight.addingTimeInterval(86400 * 184)
            #expect(local.isDate(clock.date(at: later, calendar: local), inSameDayAs: later))
            #expect(SkyClock().date(at: later, calendar: local) == later)
        }
    }

    @Test func manualConditionsAndIndependentWind() throws {
        let data = Data("""
        {"timezone":"UTC","current":{"temperature_2m":2,"weather_code":71,"is_day":1,
         "wind_speed_10m":10,"cloud_cover":90}}
        """.utf8)
        let reading = try WeatherReading(data: data, fetchedAt: start)
        var clock = SkyClock()
        func sky() -> Atmosphere { clock.sample(at: start, calendar: utc, reading: reading) }
        #expect(sky().weather == .snow)
        #expect(sky().wind == 0.2)
        clock.select(.sunset)
        #expect(sky().gold == 1)
        #expect(sky().weather == .clear)
        clock.override = .downpour
        clock.windy = true
        #expect(sky().weather == .downpour && sky().wind == 1)
        clock.override = nil
        #expect(sky().weather == .snow && sky().wind == 1)
    }

    @Test func visitsAreSparseAndStormFlashesRequireOptIn() {
        var visits = Set<SkyEvent>()
        var occupied = 0
        for second in 0..<3600 {
            var a = Atmosphere()
            var b = Atmosphere()
            a.effects(seconds: Double(second), seed: 8, demo: false, lightning: false)
            b.effects(seconds: Double(second), seed: 8, demo: false, lightning: false)
            #expect(a == b)
            if let event = a.event {
                occupied += 1
                visits.insert(event)
                #expect((0...1).contains(a.eventProgress))
            }
        }
        #expect(occupied > 0 && occupied < 360)
        #expect(visits.contains(.birds))
        #expect(!visits.contains(.shootingStar))
        var sky = Atmosphere(weather: .storm)
        sky.effects(seconds: 5.2, seed: 0, demo: true, lightning: false)
        #expect(sky.flash == 0)
        sky.effects(seconds: 5.2, seed: 0, demo: true, lightning: true)
        #expect(sky.flash > 0)
        #expect(!sky.needsLighting(from: Atmosphere(weather: .storm)))
    }

    @Test func cloudsSoftenShadowsAndOpeningsGateTheSun() {
        let window = RoomItem(kind: .window)
        let sky = Atmosphere(weather: .overcast, cloud: 1)
        let layout = RoomLayout(items: [window])
        let cloud = Daylight(layout, sky: sky)
        let sun = Daylight(layout)
        #expect(sun.strength > cloud.strength)
        #expect(cloud.sunlight(at: [-1, 0, 0]) == 0)
        let closed = RoomLayout(items: [])
        #expect(Daylight(closed).floor(x: 0, z: 0) == Daylight(closed, sky: sky).floor(x: 0, z: 0))
    }
}

@MainActor
struct EnvironmentLifecycleTests {
    @Test func fixedLightInvalidatesOnPresetWeatherAndModeChanges() {
        let room = RoomEnvironment()
        let now = Date(timeIntervalSinceReferenceDate: 700_000_000)
        room.clock.select(.morning)
        let morning = room.sample(at: now)
        #expect(room.sample(at: now.addingTimeInterval(10)) == morning)
        room.clock.select(.rainyNight)
        #expect(room.sample(at: now).night == 1)
        room.clock.override = .snow
        #expect(room.sample(at: now).weather == .snow)
        room.clock.windy = true
        #expect(room.sample(at: now).wind == 1)
        room.clock = SkyClock()
        #expect(room.sample(at: now) == room.clock.sample(at: now, calendar: room.calendar, reading: room.weather.reading))
    }

    @Test func pauseStopsMotionWithoutEditingTheClock() {
        let room = RoomEnvironment()
        room.clock = SkyClock(mode: .fixed, minute: 480, override: .snow, paused: true)
        let a = room.frame(delta: 0.1)
        let b = room.frame(delta: 0.1)
        #expect(a.time == b.time)
        #expect(a.sky == b.sky)
        #expect(a.sky.weather == .snow)
        #expect(a.sky.flash == 0 && a.sky.event == nil)
    }

    @Test func canceledLightCannotOverwriteAReopenedRoom() async throws {
        let layout = RoomLayout(items: [RoomItem(kind: .window)])
        let light = Daylight(layout)
        let target = Relighting(layout: layout, light: light)
        let floor = try Shell.floor(light)
        try target.bind(floor, .floor)
        target.update(.preset(.sunset))
        target.cancel()
        target.update(.preset(.rainyNight))
        for _ in 0..<200 {
            if target.light.sky.night == 1 { break }
            try await Task.sleep(for: .milliseconds(50))
        }
        #expect(target.light.sky == .preset(.rainyNight))
    }
}
