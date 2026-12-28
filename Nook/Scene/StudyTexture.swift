import Foundation

/// A one-row palette with an optional painted top surface below it. Only
/// object-local details are baked here, so the furniture can move freely.
enum StudyTexture {
    static let width = 128

    enum Surface {
        case desk, nightstand, rug, mattress

        var rows: Int {
            switch self {
            case .desk: 56
            case .nightstand: 40
            case .rug: 96
            case .mattress: 128
            }
        }
    }

    static func lit(_ color: SIMD3<Float>, daylight: Float) -> SIMD3<Float> {
        let shade = color * SIMD3<Float>(0.46, 0.47, 0.69) + [9, 6, 18]
        return shade + (color - shade) * min(1, max(0, daylight))
    }

    static func bake(palette: [UInt8], surface: Surface?, daylight: Float) -> [UInt8] {
        let stride = width * 4
        precondition(palette.count <= stride)
        var pixels = [UInt8](repeating: 255, count: stride * (1 + (surface?.rows ?? 0)))
        pixels.replaceSubrange(0..<palette.count, with: palette)
        guard let surface else { return pixels }
        for row in 0..<surface.rows {
            let v = Float(row) / Float(surface.rows - 1)
            for column in 0..<width {
                let u = Float(column) / Float(width - 1)
                let light: SIMD3<Float>
                switch surface {
                case .desk: light = desk(x: 1.72 * u - 0.86, z: 0.75 * v - 0.375, daylight: daylight)
                case .nightstand: light = nightstand(x: u - 0.5, z: v - 0.5, daylight: daylight)
                case .mattress:
                    let pillow = spot((u - 0.5) / 0.42, (v - 0.17) / 0.125)
                    let cover = ramp((v - 0.23 - 0.05 * u) * 14)
                    light = lit(SIMD3<Float>(251, 216, 172) * (1 - 0.42 * pillow - 0.23 * cover), daylight: daylight)
                case .rug: light = rug(x: u - 0.5, z: v - 0.5, daylight: daylight)
                }
                let index = (row + 1) * stride + column * 4
                for c in 0..<3 {
                    pixels[index + c] = UInt8(clamping: Int(light[c]))
                }
            }
        }
        return pixels
    }

    private static func ramp(_ x: Float) -> Float {
        let t = min(1, max(x, 0))
        return t * t * (3 - 2 * t)
    }

    private static func spot(_ x: Float, _ z: Float) -> Float {
        exp(-(x * x + z * z))
    }

    private static func grain(_ x: Float, _ z: Float) -> Float {
        let phase = z * 180 + sin(x * 3 + z * 6) * 1.4
        return 2.5 * sin(phase) + 2 * cos(phase * 0.57 + 3 * x)
    }

    private static func desk(x: Float, z: Float, daylight: Float) -> SIMD3<Float> {
        let mug = spot((x + 0.56) / 0.123, (z - 0.232) / 0.087)
        let lamp = spot((x + 0.72) / 0.138, (z + 0.20) / 0.145)
        let monitor = spot((x + 0.025) / 0.30, (z + 0.13) / 0.155)
        let mat = ramp((0.46 - abs(x)) * 15) * ramp((0.19 - abs(z - 0.15)) * 23)
        let occlusion = min(0.86, 0.69 * mug + 0.58 * monitor + 0.63 * lamp + 0.48 * mat)
        let light = 1 - occlusion
        let glow = spot((x + 0.59) / 0.28, (z - 0.01) / 0.26)
        let base = SIMD3<Float>(228, 119, 31) * light + SIMD3(repeating: grain(x, z) + 6 * x)
        return lit(base, daylight: daylight) + SIMD3(72, 81, 31) * glow * light + SIMD3(46, 14, 17) * occlusion
    }

    private static func nightstand(x: Float, z: Float, daylight: Float) -> SIMD3<Float> {
        let contact = spot(x / 0.19, (z + 0.16) / 0.17)
        let glow = spot(x / 0.55, (z + 0.08) / 0.55)
        let base = SIMD3<Float>(225, 121, 34) * (1 - 0.76 * contact)
        return lit(base, daylight: daylight) + SIMD3(97, 73, 16) * glow + SIMD3(repeating: grain(x, z))
    }

    private static func rug(x: Float, z: Float, daylight: Float) -> SIMD3<Float> {
        let edge = max(abs(x), abs(z) * 0.80 + 0.10)
        let dx = abs(abs(x) - 0.334), dz = abs(z) * 0.80
        let medallion = max(dx, dz) < 0.103 && dx + dz < 0.168
        let cross = max(dx, dz) < 0.066 && min(dx, dz) < 0.022
        let border = edge > 0.405 && edge < 0.475
        let dye: SIMD3<Float> = (border || medallion) && !cross ? [196, 56, 38] : [244, 191, 131]
        let threads = 2 * sin(z * 225) + 2 * cos(x * 186)
        let tint = dye * (0.95 - x * 0.13 + z * 0.08) + SIMD3<Float>(repeating: threads)
        return lit(tint, daylight: daylight)
    }
}
