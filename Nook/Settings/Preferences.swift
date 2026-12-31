import Foundation

enum Language: String, Codable, CaseIterable {
    case system, en, ru

    var locale: Locale {
        self == .system ? .autoupdatingCurrent : Locale(identifier: rawValue)
    }

    func text(_ key: String) -> String {
        #if SWIFT_PACKAGE
        let bundle = Bundle.module
        #else
        let bundle = Bundle.main
        #endif
        let code = self == .system ? bundle.preferredLocalizations.first ?? "en" : rawValue
        guard let path = bundle.path(forResource: code, ofType: "lproj"), let localized = Bundle(path: path) else {
            return key
        }
        return localized.localizedString(forKey: key, value: key, table: nil)
    }
}

enum CameraAngle: String, Codable, CaseIterable {
    case classic, wide, overhead
    var camera: OrbitCamera {
        var camera = OrbitCamera.room
        switch self {
        case .classic: break
        case .wide: camera.azimuth = 0.53
        case .overhead: camera.elevation = 0.82
        }
        return camera
    }
}

struct Preferences: Codable, Equatable {
    var language = Language.system
    var camera = CameraAngle.classic
    var display = DisplayOptions()
    var antialiasing = true
    var glow = true
    var integrations = IntegrationOptions()
    var sound = SoundPreferences()
    var roaming = true
    var cursor = true

    struct Saved: Codable {
        var preferences: Preferences
        var side: Double
        var fps: Int
        var pinned: Bool
        var clock: SkyClock

        static let key = "Nook.settings.v1"

        static func load(_ defaults: UserDefaults?) -> Self? {
            guard let data = defaults?.data(forKey: key),
                  var value = try? JSONDecoder().decode(Self.self, from: data) else { return nil }
            if ![400, 480, 560].contains(value.side) { value.side = 480 }
            if ![30, 60].contains(value.fps) { value.fps = 60 }
            value.clock.minute = min(1439, max(0, value.clock.minute))
            value.clock.anchor = Date()
            if ![60, 180, 360, 720].contains(value.clock.speed) { value.clock.speed = 360 }
            value.preferences.sound.volume = min(1, max(0, value.preferences.sound.volume))
            value.preferences.integrations.idleMinutes = min(60, max(1, value.preferences.integrations.idleMinutes))
            return value
        }
    }
}

/// Keep explicit clicks independent of observed state. Each override lasts
/// until the user resets automation or switches rooms.
extension RoomSwitches {
    func resolved(in layout: RoomLayout, preferences: Preferences, state: SystemState,
                  overrides: Set<UUID>) -> Self {
        var result = self
        result.appearance = preferences.display
        let options = preferences.integrations
        result.lowPower = options.power && state.power == .low
        result.dimmed = options.focus && state.focus == true
        for item in layout.items where !overrides.contains(item.id) {
            switch item.kind {
            case .monitor:
                if options.idle && state.idle == true {
                    result.monitors[item.id] = Display.sleep.rawValue
                } else if options.foreground {
                    switch state.foreground {
                    case .browser: result.monitors[item.id] = Display.browser.rawValue
                    case .editor: result.monitors[item.id] = nil
                    default: break
                    }
                }
            case .deskLamp where options.power && state.power == .external:
                result.off.remove(item.id)
            case .turntable where options.audio:
                if let playing = state.audio {
                    if playing { result.playing.insert(item.id) }
                    else { result.playing.remove(item.id) }
                }
            default: break
            }
        }
        return result
    }
}
