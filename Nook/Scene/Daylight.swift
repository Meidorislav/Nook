import Foundation
import simd

/// Generate the soft diffuse maps on layout changes only. Coordinates are in
/// room meters, so a change in wall topology never changes the texture scale.
struct Daylight {
    typealias RGB = SIMD3<Float>
    private let furniture: [RoomItem]
    let windows: [RoomItem]
    let lamps: [SIMD3<Float>]
    var strength: Float { windows.isEmpty ? 0 : 1 }

    init(_ layout: RoomLayout) {
        windows = layout.items.filter { $0.kind == .window }
        furniture = layout.items.filter { $0.kind != .window }
        lamps = layout.items.compactMap { item in
            let local: SIMD3<Float>
            switch item.kind {
            case .desk: local = [-0.64, 1.31, -0.29]
            case .nightstand: local = [0, 0.93, -0.08]
            default: return nil
            }
            return item.position + simd_quatf(angle: item.angle, axis: [0, 1, 0]).act(local * item.kind.scale)
        }
    }

    private func smooth(_ value: Float) -> Float {
        let t = min(1, max(0, value))
        return t * t * (3 - 2 * t)
    }

    /// Trace from the receiving surface back through each opening, including
    /// the shadow of the central rail. The two walls receive mirrored light.
    func sunlight(at p: SIMD3<Float>) -> Float {
        var sun: Float = 0
        for window in windows {
            let left = window.wall == .left
            let distance = (left ? p.x : p.z) + RoomLayout.halfSize
            if distance < 0.001 { continue }
            let lateral = (left ? p.z : p.x) + 0.88 * distance - window.offset
            let above = p.y + distance * 0.61 - window.sill
            let edge = min(window.width / 2 - abs(lateral), min(above, window.kind.height - above))
            let softness = 0.045 + 0.038 * distance
            let rail = abs(lateral) - 0.063
            sun += smooth(0.5 + min(edge, rail) / softness)
        }
        return min(1.25, sun)
    }

    private func light(at point: SIMD3<Float>, base: RGB) -> RGB {
        let shade = RGB(0.43, 0.54, 0.86)
        var color = windows.isEmpty ? base * shade + RGB(4, 3, 29) : base
        color += RGB(95, 78, 20) * sunlight(at: point)
        for lamp in lamps {
            let d = simd_distance_squared(point, lamp)
            color += RGB(106, 78, 20) / (1 + d * 6)
        }
        return color
    }

    func floor(x: Float, z: Float) -> RGB {
        let plank = (z + RoomLayout.halfSize) / 0.19
        let band = 8 * sin(4 * floorf(plank)) - 19 * smooth(1 - abs(plank.rounded() - plank) * 13)
        let grain = sin(z * 162 + 1.6 * sin(2 * x + 5 * z)) * 3 + sin(z * 64 + x * 5) * 3
        let shade = 0.76 + 0.24 * smooth((min(x, z) + 2.1) / 0.81)
        var contact: Float = 0
        for item in furniture {
            let rug = item.kind == .rug
            let reach: Float = rug ? 0.085 : 0.32
            let dx = max(0, abs(x - item.x) - item.width * (rug ? 0.49 : 0.36))
            let dz = max(0, abs(z - item.z) - item.depth * (rug ? 0.49 : 0.36))
            let coverage = 1 / (1 + (dx * dx + dz * dz) * 2.6 / (reach * reach))
            contact = max(contact, (rug ? 0.29 : 0.55) * coverage)
        }
        let wood = RGB(172, 82, 28) * shade + RGB(repeating: band + grain)
        return light(at: [x, 0, z], base: wood) * (1 - contact) + RGB(9, 6, 12)
    }

    func plaster(_ wall: Wall, horizontal u: Float, height y: Float) -> RGB {
        let s = RoomLayout.halfSize
        let p: SIMD3<Float> = wall == .left ? [-s, y, -u] : [u, y, -s]
        let corner = min(p.x + p.z + 2 * s, y)
        let texture = 3 * sin(9 * u + 3 * y + cos(11 * u - y)) * cos(7 * y + 2 * u) + 1.4 * cos(19 * u - 23 * y)
        let occlusion = 0.62 + 0.38 * smooth(corner * 1.34)
        let base = wall == .left ? RGB(164, 100, 67) : RGB(187, 120, 74)
        let tint = base * occlusion + RGB(repeating: texture - y * 10)
        var color = light(at: p, base: tint) + RGB(3, 1, 14)
        // Warm light reflected from the jamb and sill onto adjacent plaster.
        for window in windows where window.wall == wall {
            let dx = max(0, abs((wall == .left ? -u : u) - window.offset) - window.width / 2)
            let dy = max(0, abs(y - window.position.y) - window.kind.height / 2)
            let spill = 1 / (1 + 16 * (dx * dx + dy * dy))
            color += RGB(57, 34, 3) * spill
        }
        if y < 0.095 { color *= 0.7 }
        return color
    }
}
