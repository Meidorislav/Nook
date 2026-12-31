import Foundation
import Testing
@testable import Nook

@MainActor
struct PreferencesTests {
    @Test func settingsSurviveMultipleLaunchesWithoutSavingSignals() throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = LayoutStore(directory: URL.temporaryDirectory.appendingPathComponent(suite))
        let controls = Controls(store: store, defaults: defaults)
        #expect(!controls.preferences.sound.enabled && controls.preferences.integrations == IntegrationOptions())
        controls.side = 560
        controls.pinned = true
        controls.fps = 30
        controls.preferences.language = .ru
        controls.preferences.camera = .overhead
        controls.preferences.display.theme = .coastal
        controls.preferences.integrations.idle = true
        controls.preferences.sound[.purr] = 0.41
        controls.preferences.roaming = false
        controls.setLighting(.sunset)
        controls.environment.clock.windy = true
        for _ in 0..<2 {
            let reopened = Controls(store: store, defaults: defaults)
            #expect(reopened.preferences == controls.preferences)
            #expect(reopened.fps == 30 && reopened.pinned && reopened.side == 560)
            #expect(reopened.environment.clock.preset == .sunset && reopened.environment.clock.windy)
            #expect(reopened.signals == SystemState() && reopened.overrides.isEmpty)
        }
        defaults.set(Data([0]), forKey: Preferences.Saved.key)
        #expect(Controls(store: store, defaults: defaults).preferences == Preferences())
    }

    @Test func selectionAndIdleRespectManualChanges() throws {
        let controls = Controls(store: LayoutStore(directory: URL.temporaryDirectory.appendingPathComponent(UUID().uuidString)))
        let layout = controls.layout
        let monitor = try #require(layout.items.first { $0.kind == .monitor })
        controls.preferences.integrations.foreground = true
        controls.preferences.integrations.idle = true
        let state = SystemState(foreground: .browser, idle: true)
        func display(_ state: SystemState) -> RoomSwitches.Display {
            controls.switches.resolved(in: layout, preferences: controls.preferences, state: state,
                                       overrides: controls.overrides).display(for: monitor)
        }
        #expect(display(state) == .sleep)
        #expect(display(SystemState(foreground: .browser)) == .browser)
        controls.activate(monitor.id)
        controls.preferences.integrations.cpu = true
        #expect(display(state) == .sunset)
        controls.resumeAutomation()
        #expect(display(state) == .sleep)
        controls.preferences.integrations = IntegrationOptions()
        #expect(display(state) == .sunset)
    }

    @Test func signalsAffectOnlyEnabledItems() {
        let deck = RoomItem(kind: .turntable)
        let lamp = RoomItem(kind: .deskLamp)
        let layout = RoomLayout(items: [deck, lamp])
        var original = RoomSwitches()
        original.off.insert(lamp.id)
        var preferences = Preferences()
        let state = SystemState(audio: true, power: .external, focus: true)
        func resolve(_ state: SystemState) -> RoomSwitches {
            original.resolved(in: layout, preferences: preferences, state: state, overrides: [])
        }
        #expect(resolve(state) == original)
        preferences.integrations = IntegrationOptions(audio: true, power: true, focus: true)
        let active = resolve(state)
        #expect(active.dimmed && active.playing.contains(deck.id) && !active.off.contains(lamp.id))
        preferences.integrations.focus = false
        let battery = resolve(SystemState(audio: false, power: .low, focus: true))
        #expect(battery.lowPower && !battery.dimmed && battery.playing.isEmpty && battery.off.contains(lamp.id))
        #expect(resolve(SystemState()) == original)
    }

    @Test func changingSpeedPreservesDisplayedMinute() {
        let environment = RoomEnvironment()
        let now = Date()
        environment.changeMode(.demo, speed: 60, now: now)
        let later = now.addingTimeInterval(45)
        let before = environment.clock.date(at: later, calendar: environment.calendar)
        environment.changeMode(.demo, speed: 720, now: later)
        let after = environment.clock.date(at: later, calendar: environment.calendar)
        #expect(abs(before.timeIntervalSince(after)) < 60)
        #expect(environment.clock.speed == 720)
    }

    @Test func translatedDynamicLabels() {
        var labels = SettingsPage.allCases.map { $0.rawValue.capitalized }
        labels += ItemKind.allCases.map(\.title)
        labels += WeatherKind.allCases.map(\.title)
        labels += SoundCue.allCases.map(\.title)
        labels += RoomTheme.allCases.map { $0.rawValue.capitalized }
        labels += ["Settings…", "Nook Settings", "Dim decorative lights", "Launch at login"]
        for key in labels {
            #expect(Language.en.text(key) == key)
            #expect(Language.ru.text(key) != key)
        }
    }
}
