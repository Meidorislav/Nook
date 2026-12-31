import simd
import Foundation

/// Evaluate the light at the actual world position of a material sample.
/// The pose is independent of the source model's art direction scale.
struct SurfaceLight {
    typealias Point = SIMD3<Float>
    let light: Daylight
    let pose: Pose
    let kind: ItemKind
    let receiver: Int

    func world(_ p: Point) -> Point {
        let offset = Pose.rotate(p.x, p.z, turns: pose.turns)
        return Point(pose.x + offset.x, pose.y + p.y, pose.z + offset.y)
    }

    func sample(_ base: Point, at p: Point, sunScale: Float = 1) -> Point {
        light.illuminate(base, at: world(p), receiver: receiver, sunScale: sunScale)
    }

    /// Emissive faces keep their original UVs throughout a rebake. Their
    /// palette samples share a separate swatch from any diffuse face.
    func adjustEmission(_ mesh: StudyAtlas, pixels: inout [UInt8]) {
        let switches = light.switches
        let strength: Float
        switch kind {
        case .tower, .turntable: strength = switches.decorativeLevel
        case .deskLamp, .bedsideLamp: strength = switches.lampLevel
        case .monitor: strength = switches.screenLevel
        default: return
        }
        let pc = switches.appearance.pcLight
        guard strength != 1 || (kind == .tower && pc != .cyan) else { return }
        for face in mesh.faces where face.emissive {
            let pixel = Int(mesh.uv[face.range.lowerBound].x) * 4
            let value = (kind == .tower ? pc.tint(face.color) : face.color) * strength
            for c in 0..<3 { pixels[pixel + c] = UInt8(clamping: Int(value[c])) }
        }
    }

    /// Pack each polygon into a local patch of the filtered color atlas. The
    /// longest edges get more samples so a shadow can cross a single facet.
    func paint(_ mesh: StudyAtlas, pixels: inout [UInt8], coordinates: inout [SIMD2<Float>]) {
        let width = StudyTexture.width
        var row = pixels.count / (width * 4) + 1
        var column = 0, line = 0
        let fabric = kind == .duvet || kind == .pillow || kind == .chair
        let density: Float = fabric ? 48 : 22
        let theme = light.switches.appearance.theme
        for face in mesh.faces where !face.emissive && face.range.lowerBound != mesh.topStart {
            let first = face.range.lowerBound
            let a = mesh.vertices[first]
            let edge = mesh.vertices[first+1] - a
            let cross = simd_cross(edge, mesh.vertices[first+2] - a)
            guard simd_length_squared(cross) > 1e-18 else { continue }
            let u = simd_normalize(edge)
            let normal = simd_normalize(cross)
            let v = simd_cross(normal, u)
            var lo = SIMD2<Float>.zero, hi = lo
            for index in face.range {
                let d = mesh.vertices[index] - a
                let st = SIMD2(simd_dot(d, u), simd_dot(d, v))
                coordinates[index] = st
                lo = simd_min(lo, st)
                hi = simd_max(hi, st)
            }
            let span = simd_max(hi - lo, SIMD2(repeating: 0.00001))
            let w = min(60, 2 + Int(span.x * density)), h = min(60, 2 + Int(span.y * density))
            if column + w + 2 > width {
                row += line
                line = 0
                column = 0
            }
            line = max(line, h + 2)
            let required = (row + line) * width * 4
            if required > pixels.count {
                pixels.append(contentsOf: repeatElement(36, count: required - pixels.count))
            }
            let resolution = SIMD2(Float(w-1), Float(h-1))
            for index in face.range {
                let t = (coordinates[index] - lo) / span
                coordinates[index] = SIMD2(Float(column) + 1.5, Float(row) + 1.5) + t * resolution
            }
            let steps = span / resolution
            let origin = a + u * lo.x + v * lo.y
            let pigment = theme.material(face.color, kind: kind)
            let shadow = pigment * Point(0.20, 0.21, 0.38) + [4, 3, 10]
            let sunScale = fabric ? 0.21 + 0.36 * abs(normal.y) : 0.40 + 0.57 * abs(normal.y)
            // Bilinear sampling can cross a triangle edge on an MSAA
            // subsample. Duplicate the edge texels into a one-pixel gutter.
            for y in 0..<h {
                let start = origin + v * (Float(y) * steps.y)
                for x in 0..<w {
                    let p = start + u * (Float(x) * steps.x)
                    let value = face.shade + (p.y - 0.65) * 0.22 + p.x * 0.17 - p.z * 0.10
                    let level = min(1, max(0, value))
                    var base = shadow + (pigment - shadow) * level
                    if fabric {
                        let nap = sin(27 * p.x + 5 * p.z) * cos(30 * p.z + 11 * p.y)
                        base *= 1 + 0.041 * nap + 0.017 * sin(91 * p.x - 56 * p.y)
                    }
                    var result = sample(base, at: p * kind.scale, sunScale: sunScale)
                    if kind == .duvet {
                        result += base * theme.quiltBounce * (1 - light.strength)
                    }
                    if kind == .plant {
                        let bounce = p.y > 0.45 ? Point(0.19, 0.47, 0.20) : Point(0.53, 0.27, 0.04)
                        result += base * bounce * (1 - light.strength)
                    }
                    let pixel = ((row + 1 + y) * width + column + 1 + x) * 4
                    for c in 0...2 { pixels[pixel+c] = UInt8(clamping: Int(result[c])) }
                }
                let left = ((row + 1 + y) * width + column) * 4
                let right = left + 4 * (w + 1)
                for c in 0...2 {
                    pixels[left + c] = pixels[left + 4 + c]
                    pixels[right + c] = pixels[right - 4 + c]
                }
            }
            for i in 0..<(4 * (w + 2)) {
                let top = (row * width + column) * 4 + i
                let bottom = top + (h + 1) * width * 4
                pixels[top] = pixels[top + width * 4]
                pixels[bottom] = pixels[bottom - width * 4]
            }
            column += w + 2
        }
    }
}
