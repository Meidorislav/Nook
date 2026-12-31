import Foundation

/// A one-row palette with an optional filtered top surface below it. The
/// surface uses support-local coordinates, including its children's shadows.
enum StudyTexture {
    static let width = 128
    typealias RGB = SIMD3<Float>

    enum Surface: CaseIterable {
        case desk, nightstand, rug, mattress, deskMat

        var rows: Int {
            switch self {
            case .desk: 56
            case .nightstand: 64
            case .rug: 96
            case .mattress: 128
            case .deskMat: 48
            }
        }

        var kind: ItemKind {
            switch self {
            case .desk: .desk
            case .nightstand: .nightstand
            case .rug: .rug
            case .mattress: .mattress
            case .deskMat: .deskMat
            }
        }
    }

    static func lit(_ color: RGB, daylight: Float) -> RGB {
        let shade = color * RGB(0.46, 0.47, 0.69) + [9, 6, 18]
        return shade + (color - shade) * min(1, max(0, daylight))
    }

    /// The actual contact size of a display foot or a lamp base is smaller
    /// than the item's footprint. Rotate the offset along with the support.
    private struct Contact {
        let center, halfExtent: SIMD2<Float>
        let radius: Float
        let strength: Float
        let rounded: Bool
        let glow: SIMD2<Float>?

        init(_ child: RoomItem, enabled: Bool) {
            var half = SIMD2(child.kind.width, child.kind.depth) / 2
            var offset = SIMD2<Float>.zero
            var lamp: SIMD2<Float>?
            switch child.kind {
            case .monitor: half.x *= 0.38
            case .mug:
                half.x *= 0.64
                offset.x = -0.035
            case .deskLamp:
                half.x *= 0.42
                offset.x = -0.115
                lamp = [0.09, 0.17]
            case .bedsideLamp:
                half *= 0.62
                lamp = .zero
            default: break
            }
            func rotate(_ p: SIMD2<Float>) -> SIMD2<Float> {
                Pose.rotate(p.x, p.y, turns: child.turns)
            }
            let position = SIMD2(child.x, child.z)
            center = position + rotate(offset)
            glow = enabled ? lamp.map { position + rotate($0) } : nil
            halfExtent = child.turns.isMultiple(of: 2) ? half : SIMD2(half.y, half.x)
            rounded = [.mug, .succulent, .mouse, .pillow, .headphones].contains(child.kind)
            radius = min(0.105, 0.027 + child.kind.height * 0.12)
            strength = child.kind == .deskMat ? 0.36 : 0.72
        }

        func shadow(at p: SIMD2<Float>) -> Float {
            if rounded {
                let d = (p - center) / (halfExtent + SIMD2(repeating: radius * 0.33))
                return strength * exp(-(d.x * d.x + d.y * d.y))
            }
            let dx = max(0, abs(p.x - center.x) - halfExtent.x * 0.81)
            let dz = max(0, abs(p.y - center.y) - halfExtent.y * 0.8)
            return strength * exp(-(dx * dx + dz * dz) / (radius * radius))
        }
    }

    static func bake(palette: [UInt8], surface: Surface?, daylight: Float, children: [RoomItem] = [],
                     lighting: SurfaceLight? = nil) -> [UInt8] {
        let stride = width * 4
        precondition(palette.count <= stride)
        var pixels = [UInt8](repeating: 255, count: stride * (1 + (surface?.rows ?? 0)))
        pixels.replaceSubrange(0..<palette.count, with: palette)
        guard let surface else { return pixels }
        let widthMeters = surface == .rug ? 1.56 * surface.kind.scale : surface.kind.width
        let dimensions = SIMD2(widthMeters, surface.kind.depth)
        let contacts = children.filter { $0.kind != .tower && $0.kind != .cat }.map {
            Contact($0, enabled: lighting?.light.switches.off.contains($0.id) != true)
        }
        let theme = lighting?.light.switches.appearance.theme ?? .classic
        let lampLevel = lighting?.light.switches.lampLevel ?? 1
        let lampGlow = RGB(110, 93, 38) * lampLevel * (lighting == nil ? 1 : 1.06 - 0.65 * daylight)
        for row in 0..<surface.rows {
            let z = Float(row) / Float(surface.rows - 1) - 0.5
            for column in 0..<width {
                let x = Float(column) / Float(width - 1) - 0.5
                let point = SIMD2(x, z) * dimensions
                let diffuse = base(surface, x: x, z: z, theme: theme)
                var light: RGB
                if let lighting {
                    let p = RGB(point.x, surface.kind.height, point.y)
                    light = lighting.sample(diffuse, at: p)
                } else {
                    light = lit(diffuse, daylight: daylight)
                }
                if surface == .rug {
                    light += diffuse * RGB(0.42, 0.21, 0.08) * (1 - daylight)
                }
                if surface == .desk {
                    light += diffuse * RGB(0.18, 0.10, 0.02) * (1 - daylight)
                }
                var occlusion: Float = 0
                for c in contacts {
                    occlusion = max(occlusion, c.shadow(at: point))
                    if let lamp = c.glow {
                        let d = point - lamp
                        light += lampGlow * exp(-9 * (d.x*d.x + d.y*d.y))
                    }
                }
                light += (RGB(36, 14, 26) - light) * occlusion
                let index = (row + 1) * stride + column * 4
                for c in 0..<3 {
                    pixels[index + c] = UInt8(clamping: Int(light[c]))
                }
            }
        }
        return pixels
    }

    private static func base(_ surface: Surface, x: Float, z: Float, theme: RoomTheme) -> RGB {
        switch surface {
        case .desk, .nightstand:
            let phase = z * 140 + sin(x * 5 + z * 6) * 1.4
            let grain = 4.5 * sin(phase) + 3 * cos(phase * 0.57 + 3 * x) + 2 * sin(phase * 0.23 + 4 * x)
            let shade = 0.96 + 0.08 * x + 0.06 * z
            return theme.worktop * shade + RGB(repeating: grain)
        case .mattress:
            let crease = max(abs(x), abs(z))
            return RGB(249, 215, 173) * (1 - 0.13 * max(0, 20 * crease - 9))
        case .deskMat:
            let edge = abs(x) > 0.489 || abs(z) > 0.47
            return (edge ? RGB(85, 77, 102) : RGB(54, 53, 78)) * (0.92 + x * 0.16 + z * 0.1)
        case .rug:
            let edge = max(abs(x), abs(z) * 0.80 + 0.10)
            let dx = abs(abs(x) - 0.334), dz = abs(z) * 0.80
            let medallion = max(dx, dz) < 0.103 && dx + dz < 0.168
            let cross = max(dx, dz) < 0.066 && min(dx, dz) < 0.022
            let border = edge > 0.405 && edge < 0.475
            let dye = (border || medallion) && !cross ? theme.rug.border : theme.rug.field
            let threads = 3 * sin(z * 225) + 3 * cos(x * 186) + 3 * sin(x * 28) * cos(z * 43)
            return dye * (0.95 - x * 0.13 + z * 0.08) + RGB(repeating: threads)
        }
    }
}
