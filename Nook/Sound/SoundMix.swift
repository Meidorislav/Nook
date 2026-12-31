import Foundation
import simd

enum SoundCue: String, CaseIterable, Identifiable, Sendable {
    case rain, city, wind, thunder, purr, birds, clock, switchClick = "switch", vinyl

    var id: String { rawValue }
    var title: String {
        switch self {
        case .rain: "Rain on glass"
        case .city: "Night city"
        case .wind: "Wind"
        case .thunder: "Thunder"
        case .purr: "Purring"
        case .birds: "Birdsong"
        case .clock: "Clock"
        case .switchClick: "Switches"
        case .vinyl: "Vinyl"
        }
    }

    var loops: Bool { self != .thunder && self != .switchClick }

    var defaultLevel: Double {
        switch self {
        case .rain: 0.86
        case .city: 0.53
        case .wind: 0.52
        case .thunder: 0.62
        case .purr: 0.78
        case .birds: 0.56
        case .clock: 0.23
        case .switchClick: 0.55
        case .vinyl: 0.61
        }
    }
}

struct SoundPreferences: Codable, Equatable, Sendable {
    var enabled = false
    var volume: Double = 0.55
    var spatial = true
    private var levels: [String: Double] = [:]

    subscript(cue: SoundCue) -> Double {
        get { Self.unit(levels[cue.rawValue] ?? cue.defaultLevel) }
        set { levels[cue.rawValue] = Self.unit(newValue) }
    }

    var master: Float { Float(Self.unit(volume)) }

    private static func unit(_ value: Double) -> Double {
        value.isFinite ? min(1, max(0, value)) : 0
    }
}

/// Scene gains before the user's volume controls. Each source shares the
/// camera's screen-right axis, including when following a moving cat.
struct SoundMix {
    typealias Point = SIMD3<Float>
    struct Source: Equatable {
        var level: Float
        var pan: Float
        var covered: Bool
    }

    private(set) var sources: [SoundCue: Source] = [:]
    private var orbit = OrbitCamera.room

    init() {}

    init(sky: Atmosphere, layout: RoomLayout, switches: RoomSwitches, orbit: OrbitCamera,
         catPosition: Point?, catAction: CatAction?) {
        self.orbit = orbit
        var window = Point.zero, record = Point.zero
        var count: Float = 0, uncovered: Float = 0, playing: Float = 0
        for item in layout.items {
            if item.kind == .window {
                count += 1
                let closed = item.curtains == true && switches.closed.contains(item.id)
                let weight: Float = closed ? 0.32 : 1
                uncovered += weight
                window += item.position * weight
            }
            if item.kind == .turntable && switches.playing.contains(item.id) {
                record += layout.transform(item).position
                playing += 1
            }
        }
        if count > 0 {
            let at = window / uncovered
            let transmission = uncovered / count
            let covered = transmission < 0.5
            func outside(_ cue: SoundCue, _ level: Float) {
                place(cue, level * transmission, at: at, covered: covered)
            }
            let rain: Float = switch sky.weather {
            case .rain: 0.68
            case .downpour, .storm: 1
            default: 0
            }
            let daylight = sky.day + (sky.dusk ? 0 : sky.gold)
            outside(.rain, rain)
            outside(.city, sky.night)
            outside(.wind, max(0, (sky.wind - 0.12) / 0.88))
            outside(.thunder, sky.weather == .storm ? 0.91 : 0)
            if sky.weather == .clear || sky.weather == .cloudy {
                outside(.birds, daylight * (sky.event == .birds ? 1 : 0.58) * (1 - 0.7 * sky.wind))
            }
        }
        if let position = catPosition, let action = catAction {
            let purr: Float = switch action {
            case .sleeping: 0.82
            case .reactingToUser: 1
            case .sitting, .grooming, .idle: 0.52
            default: 0
            }
            place(.purr, purr, at: position)
        }
        if playing > 0 { place(.vinyl, 1, at: record / playing) }
        // The panel's clock stays centered as the room turns.
        sources[.clock] = Source(level: 0.82, pan: 0, covered: false)
    }

    mutating func place(_ cue: SoundCue, _ level: Float, at point: Point, covered: Bool = false) {
        let local = point - orbit.target
        let projection = local.x * cos(orbit.azimuth) - local.z * sin(orbit.azimuth)
        let halfSpan = max(1, orbit.scale * 0.5)
        let pan = max(-0.88, min(0.88, projection / halfSpan))
        let distance = simd_length(local) / halfSpan
        let attenuation = 1 / (1 + 0.28 * distance * distance)
        sources[cue] = Source(level: min(1, max(0, level)) * attenuation, pan: pan, covered: covered)
    }

    func gains(_ cue: SoundCue, preferences: SoundPreferences, solo: SoundCue? = nil) -> SIMD2<Float> {
        let level = preferences.master * Float(preferences[cue])
        if let solo { return SIMD2(repeating: cue == solo ? 0.63 * level : 0) }
        guard preferences.enabled, let source = sources[cue] else { return .zero }
        let pan = preferences.spatial ? source.pan : 0
        // Equal power, with headroom even for a fully lateral source.
        let pair = SIMD2(sqrt(0.5 * (1 - pan)), sqrt(0.5 * (1 + pan)))
        return pair * (level * source.level)
    }
}

/// Thunder follows visible lightning with an acoustic delay. With flashes
/// disabled, use distant rumbles on a separate, slower real-time cadence.
struct ThunderClock {
    private var next: TimeInterval?
    private var previous: TimeInterval?
    private var bright = false

    mutating func advance(sky: Atmosphere, now: TimeInterval) -> Bool {
        guard sky.weather == .storm else { self = Self(); return false }
        let flash = sky.flash > 0.15
        if next == nil { next = now + 7 }
        if flash && !bright && now - (previous ?? -.infinity) > 9 { next = now + 0.85 }
        bright = flash
        guard let next, now >= next else { return false }
        previous = now
        self.next = now + 23
        return true
    }
}
