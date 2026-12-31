import Foundation

/// Runtime controls are keyed by identity, independent of placement and parent.
struct RoomSwitches: Equatable, Sendable {
    enum Display: Int {
        case code, sunset, sleep, browser

        var next: Display {
            switch self {
            case .code, .browser: .sunset
            case .sunset: .sleep
            case .sleep: .code
            }
        }
    }

    var appearance = DisplayOptions()
    var dimmed = false
    var lowPower = false

    var lampLevel: Float { lowPower ? 0.50 : 1 }
    var decorativeLevel: Float { dimmed ? 0.24 : lowPower ? 0.44 : 1 }
    var screenLevel: Float { lowPower ? 0.70 : 1 }

    var off: Set<UUID> = []
    enum WindowControl { case curtains, lights }
    var closed: Set<UUID> = []
    var lightModes: [UUID: Int] = [:]
    var playing: Set<UUID> = []
    var monitors: [UUID: Int] = [:]

    func display(for item: RoomItem) -> Display {
        Display(rawValue: monitors[item.id] ?? 0) ?? .code
    }

    func variant(for item: RoomItem) -> Int {
        switch item.kind {
        case .monitor: display(for: item).rawValue
        case .deskLamp, .bedsideLamp: off.contains(item.id) ? 1 : 0
        default: 0
        }
    }

    mutating func activate(_ item: RoomItem, window: WindowControl? = nil) {
        switch item.kind {
        case .deskLamp, .bedsideLamp:
            if !off.insert(item.id).inserted { off.remove(item.id) }
        case .window:
            if window == .curtains && item.curtains == true {
                if !closed.insert(item.id).inserted { closed.remove(item.id) }
            } else if window == .lights && item.stringLights == true {
                lightModes[item.id] = ((lightModes[item.id] ?? 0) + 1) % 3
            }
        case .turntable:
            if !playing.insert(item.id).inserted { playing.remove(item.id) }
        case .monitor:
            let next = display(for: item).next
            monitors[item.id] = next == .code ? nil : next.rawValue
        default:
            break
        }
    }
}
