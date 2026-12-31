import Foundation
import simd

/// All lighting coordinates are in room meters. Color values are authored in
/// the same 0...255 palette as the material textures, before the Metal pass.
struct Daylight {
    typealias RGB = SIMD3<Float>
    private let furniture: [RoomItem]
    let windows: [RoomItem]
    let openings: [RoomItem]
    let closedWindows: Set<UUID>
    let lamps: [SIMD3<Float>]
    private var shadows: [WindowShadow]
    private let ambient: RGB
    private let direct: RGB
    private let feet: [SIMD2<Float>]
    private let penumbras: [Penumbra]

    /// A finite lamp makes soft, short shadows on the boards opposite the
    /// light. Store the ellipse axes once per support and lamp.
    private struct Penumbra {
        let center, axis: SIMD2<Float>
        let width, length, opacity: Float

        func coverage(_ point: SIMD2<Float>) -> Float {
            let delta = point - center
            let across = (delta.x * axis.y - delta.y * axis.x) / width
            let along = simd_dot(delta, axis) / length
            let d = along * along + across * across
            return opacity * max(0, 1 - d) * max(0, 1 - d)
        }
    }
    private struct Screen: Equatable {
        let position, color: RGB
    }
    private let screens: [Screen]
    let switches: RoomSwitches
    private let fans: [RGB]
    let strength: Float
    let sky: Atmosphere
    private let spillTint: RGB

    init(_ layout: RoomLayout, preset: LightingPreset = .morning, sky state: Atmosphere? = nil,
         switches: RoomSwitches = RoomSwitches()) {
        self.switches = switches
        let sky = state ?? .preset(preset)
        self.sky = sky
        windows = layout.items.filter { $0.kind == .window }
        let covered = Set(windows.filter { $0.curtains == true && switches.closed.contains($0.id) }.map(\.id))
        closedWindows = covered
        openings = windows.filter { !covered.contains($0.id) }
        let haze = sky.cloud
        let sun = max(0, 1 - haze * 1.25)
        strength = openings.isEmpty ? 0 : (sky.day + 0.55 * sky.gold) * (1 - 0.42 * haze)
        shadows = strength * sun < 0.001 ? [] : openings.flatMap {
            [WindowShadow($0, light: sky), WindowShadow($0, light: sky, sky: true)]
        }
        // An animated pet has its own moving contact shadow.
        furniture = layout.items.filter { !$0.kind.mounted && $0.kind != .cat && $0.parentID == nil }
        let dawn: Float = sky.dusk ? 0 : sky.gold
        let warm = RGB(67, 45, 7) * sky.day + RGB(93, 34, 4) * sky.gold
        spillTint = warm * (1 - haze * 0.65) + RGB(8, 22, 81) * sky.night
        if openings.isEmpty {
            ambient = [0.34, 0.35, 0.57]
            direct = .zero
        } else {
            let day = RGB(0.91, 0.90, 0.88) + RGB(0.08, 0.09, 0.11) * sky.noon
            let dusk = RGB(0.54, 0.39, 0.64) * sky.gold + RGB(0.05, 0.04, 0.11) * dawn
            let moon = RGB(0.13, 0.21, 0.57) * (sky.night * (1 - sky.deep * 0.28))
            ambient = (day * sky.day + dusk) * (RGB.one - RGB(0.35, 0.24, 0.06) * haze) + moon
            let rays = RGB(111, 101, 42) * sky.day + RGB(176, 98, 9) * sky.gold
            direct = (rays + RGB(-12, -16, 40) * dawn) * sun
        }
        func source(_ item: RoomItem, _ offset: RGB) -> RGB {
            let pose = layout.pose(of: item)
            let delta = Pose.rotate(offset.x, offset.z, turns: pose.turns)
            return RGB(pose.x, pose.y, pose.z) + RGB(delta.x, offset.y, delta.y) * item.kind.scale
        }
        var contacts: [SIMD2<Float>] = []
        for item in layout.items {
            func contact(_ x: Float, _ z: Float) {
                let v = source(item, [x, 0, z])
                contacts.append([v.x, v.z])
            }
            switch item.kind {
            case .desk, .bed, .nightstand:
                let dx: Float = item.kind == .desk ? 0.76 : item.kind == .bed ? 0.51 : 0.19
                let dz: Float = item.kind == .desk ? 0.34 : item.kind == .bed ? 0.85 : 0.19
                for x in [-dx, dx] { contact(x, dz); contact(x, -dz) }
            case .chair:
                for i in 0..<5 {
                    let a = Float(i) * 2 * .pi / 5
                    contact(0.276 * cos(a), 0.276 * sin(a))
                }
            default: break
            }
        }
        feet = contacts
        lamps = layout.items.compactMap { item in
            guard !switches.off.contains(item.id) else { return nil }
            return switch item.kind {
            case .deskLamp: source(item, [0.05, 0.54, 0.04])
            case .bedsideLamp: source(item, [0, 0.32, 0])
            default: nil
            }
        }
        var pools: [Penumbra] = []
        for lamp in lamps where switches.appearance.shadows {
            for item in furniture where item.kind != .rug && item.kind != .bedsideLamp {
                let origin = SIMD2(item.x, item.z)
                let delta = origin - SIMD2(lamp.x, lamp.z)
                let distance = simd_length(delta)
                guard distance > 0.07 && distance < 2.8 else { continue }
                let axis = delta / distance
                let length = min(1.42, 0.34 + item.kind.height * 0.84)
                let width = abs(axis.x) * item.depth + abs(axis.y) * item.width
                let center = origin + axis * (length * 0.54)
                pools.append(Penumbra(center: center, axis: axis, width: width * 0.65,
                                      length: length, opacity: 0.62 / (1 + distance * 0.3)))
            }
        }
        penumbras = pools
        screens = layout.items.compactMap { item in
            guard item.kind == .monitor else { return nil }
            let position = source(item, [0, 0.36, 0.18])
            return switch switches.display(for: item) {
            case .code: Screen(position: position, color: [26, 42, 87])
            case .browser: Screen(position: position, color: [58, 101, 133])
            case .sunset: Screen(position: position, color: [124, 54, 60])
            case .sleep: nil
            }
        }
        fans = layout.items.filter { $0.kind == .tower }.map { source($0, [0, 0.22, 0.30]) }
    }

    func canReuseWalls(from previous: Daylight?) -> Bool {
        guard let previous, shadows.isEmpty,
              previous.switches.appearance.theme == switches.appearance.theme,
              previous.switches.appearance.pcLight == switches.appearance.pcLight,
              previous.switches.lowPower == switches.lowPower,
              previous.switches.dimmed == switches.dimmed else { return false }
        return previous.sky == sky && previous.shadows.isEmpty && previous.windows == windows &&
            previous.openings == openings &&
            previous.lamps == lamps && previous.screens == screens && previous.fans == fans
    }

    mutating func cast(_ points: [RGB], indices: [UInt32], owner: Int) {
        guard switches.appearance.shadows else { return }
        for i in shadows.indices { shadows[i].cast(points, indices: indices, owner: owner) }
    }

    private func smooth(_ value: Float) -> Float {
        let t = min(1, max(0, value))
        return t * t * (3 - 2 * t)
    }

    func sunlight(at p: RGB, receiver: Int = -2) -> Float {
        var sun: Float = 0
        for projection in shadows where !projection.sky {
            sun += projection.transmission(p, receiver: receiver)
        }
        return min(1.15, sun)
    }

    private func lampLight(_ p: RGB) -> RGB {
        var amount: Float = 0
        for lamp in lamps {
            let distance = simd_distance_squared(p, lamp)
            let falloff = 1 / (1 + distance * 2.9)
            amount += falloff * (0.32 + falloff)
        }
        return RGB(274, 128, 22) * amount * (1.42 - 1.08 * strength) * switches.lampLevel
    }

    func illuminate(_ base: RGB, at p: RGB, receiver: Int = -2, sunScale: Float = 1) -> RGB {
        var tint = base * ambient
        var sun = sunlight(at: p, receiver: receiver)
        // The second, steeper sky projection reaches the floor beyond a
        // tall display. Fade it out above the seat to keep a single wall key.
        if p.y < 0.64 {
            for projection in shadows where projection.sky {
                let sky = projection.transmission(p, receiver: receiver)
                sun = max(sun, sky * 1.16 * smooth((0.64 - p.y) * 2.4))
            }
        }
        let reflectance = RGB(repeating: 0.24) + base * 0.0044
        tint += (direct * (sun * sunScale) + lampLight(p)) * reflectance
        if strength < 1 {
            let low = 1 - strength
            tint += RGB(5, 6, 25) * low
            var glow = RGB.zero
            for screen in screens {
                glow += screen.color * switches.screenLevel / (1 + 12 * simd_distance_squared(p, screen.position))
            }
            for fan in fans {
                glow += switches.appearance.pcLight.spill * switches.decorativeLevel / (1 + 28 * simd_distance_squared(p, fan))
            }
            tint += glow * low
        }
        // Preserve the warm midtones of the reference while deepening
        // cool shadows. Emissive texels bypass this diffuse color grade.
        let gray = simd_dot(tint, RGB(0.26, 0.60, 0.14))
        let chroma = tint - RGB(repeating: gray)
        return tint * 1.055 + chroma * 0.10 - RGB(repeating: 6)
    }

    var trim: RGB {
        if openings.isEmpty { return [0.38, 0.36, 0.62] }
        let wood = RGB(1, 0.98, 0.93) * sky.day + RGB(0.96, 0.52, 0.47) * sky.gold
        return wood * (1 - 0.23 * sky.cloud) + RGB(0.20, 0.29, 1.21) * sky.night
    }

    private func reflections(x: Float, z: Float) -> RGB {
        var color = RGB.zero
        for window in openings {
            let left = window.wall == .left
            let d = (left ? x : z) + RoomLayout.halfSize
            let u = (left ? z : x) - window.offset + 0.58 * d
            let pool = smooth(1 - abs(u) * 0.51) * smooth(1 - d * 0.27)
            if sky.night > 0 {
                let v = u + 0.028 * sin(d * 96)
                let pink = 1 / (1 + 26 * (v + 0.69) * (v + 0.69))
                let blue = 1 / (1 + 41 * (v - 0.41) * (v - 0.41))
                color += (RGB(198, 5, 102) * pink + RGB(7, 126, 181) * blue + [4, 12, 39]) * (pool * sky.night)
            }
            let warm = RGB(93, 30, 2) * sky.gold + RGB(56, 37, 5) * sky.day
            color += warm * (pool * (1 - sky.cloud * 0.83))
        }
        for lamp in lamps {
            let dx = x - lamp.x, dz = z - lamp.z
            let along = dx + dz
            let across = dx - dz
            let d = along * along * 0.85 + across * across * 4.8 + lamp.y * lamp.y * 0.23
            color += RGB(222, 96, 7) * switches.lampLevel * ((1 - strength * 0.87) / (1 + 1.75 * d * d))
        }
        return color
    }

    func floor(x: Float, z: Float) -> RGB {
        let plank = (z + RoomLayout.halfSize) / 0.19
        let board = floorf(plank)
        let phase = x * 2 + z * 5 + board
        let grain = sin(z * 162 + 1.6 * sin(phase)) * 3 + sin(z * 64 + x * 5) * 3
        let bevel = smooth(1 - abs(plank.rounded() - plank) * 12)
        let seam = smooth(1 - abs((x * 0.58 + board * 0.37).remainder(dividingBy: 1)) * 64)
        let shade = 0.72 + 0.28 * smooth((min(x, z) + 2.1) / 0.81)
        var contact: Float = 0
        for item in furniture {
            let rug = item.kind == .rug
            let reach: Float = rug ? 0.085 : 0.32
            let dx = max(0, abs(x - item.x) - item.width * (rug ? 0.49 : 0.36))
            let dz = max(0, abs(z - item.z) - item.depth * (rug ? 0.49 : 0.36))
            let coverage = 1 / (1 + (dx * dx + dz * dz) * 2.6 / (reach * reach))
            contact = max(contact, (rug ? 0.29 : 0.56) * coverage)
        }
        for foot in feet {
            let d = simd_distance_squared(foot, SIMD2(x,z))
            contact = max(contact, 0.86 / (1 + d * 87))
        }
        for pool in penumbras {
            contact = max(contact, pool.coverage([x,z]) * (1 - 0.62 * strength))
        }
        let wood = switches.appearance.theme.floor * shade + RGB(repeating: grain + 10 * sin(4 * board))
        var light = illuminate(wood, at: [x, 0, z], sunScale: 1.15)
        light += reflections(x: x, z: z) * (1 + grain * 0.024)
        return light * ((1 - contact) * (1 - bevel * 0.18 - seam * 0.11)) + [5, 2, 6]
    }

    func plaster(_ wall: Wall, horizontal u: Float, height y: Float) -> RGB {
        let s = RoomLayout.halfSize
        let p: RGB = wall == .left ? [-s, y, -u] : [u, y, -s]
        let corner = min(p.x + p.z + 2 * s, y)
        let texture = 3 * sin(9 * u + 3 * y + cos(11 * u - y)) * cos(7 * y + 2 * u) + 1.4 * cos(19 * u - 23 * y)
        let occlusion = 0.60 + 0.40 * smooth(corner * 1.45)
        let base = switches.appearance.theme.plaster(wall)
        let tint = base * occlusion + RGB(repeating: texture - y * 9)
        let key: Float = switches.appearance.theme == .classic ? 1 : 0.76
        var color = illuminate(tint, at: p, sunScale: key) + RGB(3, 1, 14)
        for window in openings {
            let horizontal = (wall == .left ? -u : u)
            if window.wall == wall {
                let dx = max(0, abs(horizontal - window.offset) - window.width / 2)
                let dy = max(0, abs(y - window.position.y) - window.kind.height / 2)
                let spill = 1 / (1 + 14 * (dx * dx + dy * dy))
                color += spillTint * spill
            } else if sky.night > 0 {
                let v = y - window.position.y + 0.25 * horizontal + 0.10
                let h = horizontal + 1.55 - 0.55 * window.offset
                let neon = RGB(6, 82, 124) * exp(-52 * h*h) + RGB(110, 7, 71) * exp(-44 * (h - 0.31) * (h - 0.31))
                color += neon * sky.night * (exp(-14 * v*v) + 0.55 * exp(-15 * (v + 0.57) * (v + 0.57)))
            }
        }
        if y < 0.095 { color *= 0.7 }
        return color
    }
}
