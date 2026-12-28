import Foundation

/// A small, filtered atlas for the fixed test layout. Its shadows are local to
/// this study. Editable furniture will need independent contact shadows.
enum StudyTexture {
    static let width = 256
    static let floorRows = 192
    static let deskRows = 60
    static let height = 1 + floorRows + deskRows

    static func bake(palette: [UInt8]) -> [UInt8] {
        let stride = width * 4
        precondition(palette.count <= stride)
        var pixels = [UInt8](repeating: 255, count: stride * height)
        pixels.replaceSubrange(0..<palette.count, with: palette)
        for row in 0..<(height - 1) {
            for column in 0..<width {
                let u = Float(column) / Float(width - 1)
                let light: SIMD3<Float>
                if row < floorRows {
                    let v = Float(row) / Float(floorRows - 1)
                    light = floor(x: 2.44 * u - 1.22, z: 2.04 * v - 1.02)
                } else {
                    let v = Float(row - floorRows) / Float(deskRows - 1)
                    light = desk(x: 1.72 * u - 1.07, z: 0.75 * v - 0.845)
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

    private static func floor(x: Float, z: Float) -> SIMD3<Float> {
        let plank = (z + 1.02) / 0.17
        let band = 8 * sin(4 * floorf(plank)) - 24 * ramp(1 - abs(plank.rounded() - plank) * 17)
        let shade = 0.64 + 0.36 * ramp((z + 0.52) * 1.2) + 0.07 * x
        let chair = spot((x + 0.62) / 0.37, (z - 0.4) / 0.32)
        let plant = spot((x - 0.87) / 0.26, (z + 0.4) / 0.23)
        let tower = spot((x - 0.36) / 0.21, (z + 0.45) / 0.38)
        let contacts = 0.54 * chair + 0.58 * plant + 0.5 * tower
        let dx = x - 0.19 * z
        let sun = ramp((0.42 - abs(abs(dx - 0.41) - 0.25) * 2) * 12)
            * ramp((0.45 - abs(z - 0.38)) * 14)
        let ambient = SIMD3<Float>(224, 135, 67) * (shade - contacts)
        let detail = grain(x, z) + band
        return ambient + SIMD3(9, 6, 25) + SIMD3(53, 78, 40) * sun + SIMD3(repeating: detail)
    }

    private static func desk(x: Float, z: Float) -> SIMD3<Float> {
        let mug = spot((x + 0.8) / 0.096, (z + 0.245) / 0.08)
        let lamp = spot((x + 0.96) / 0.16, (z + 0.68) / 0.18)
        let monitor = spot((x + 0.27) / 0.29, (z + 0.62) / 0.14)
        let mat = ramp((0.46 - abs(x + 0.21)) * 15) * ramp((0.19 - abs(z + 0.32)) * 23)
        let light = 1 - 0.47 * mug - 0.4 * monitor - 0.25 * lamp - 0.3 * mat
        let glow = spot((x + 0.8) / 0.28, (z + 0.46) / 0.26)
        return SIMD3<Float>(243, 145, 54) * light + SIMD3(46, 61, 25) * glow
            + SIMD3(repeating: grain(x, z) + 6 * x)
    }
}
