import CoreGraphics
import Foundation
import RealityKit
import simd

/// Facet colors live in horizontal ramps. The V coordinate chooses a coat
/// marking and the U coordinate changes with the deformed triangle's light.
struct CatArt {
    typealias P = SIMD3<Float>
    struct Vertex {
        let point: P
        let uv: SIMD2<Float>
    }

    enum Fur: Int, CaseIterable {
        case base, stripe, light, cream, white, inner, fold, nose, ink, eye, iris, whisker, tongue, seam
        static let count = Float(allCases.count)
    }

    @MainActor static func palette(_ coat: CatCoat) throws -> TextureResource {
        let body: [Int] = switch coat {
        case .ginger: [0xFF7507, 0xB94004, 0xFFA42B, 0xFFE0A9]
        case .silver: [0xA8AFC6, 0x525274, 0xDDDDEB, 0xFFF9E9]
        case .tuxedo: [0x36374E, 0x1B1A2C, 0x595F7C, 0xFFF5DC]
        }
        let colors = body + [0xFFFFF3, 0xED8072, 0xAD403D, 0xBC5648, 0x25172B, 0x17142B,
                             coat == .tuxedo ? 0xFFC845 : 0x96D28D, 0xFFF0CB, 0xFF8A96, 0xB18D74]
        let width = 64
        var pixels: [UInt8] = []
        for color in colors {
            let rgb = P(Float(color >> 16), Float((color >> 8) & 255), Float(color & 255))
            for i in 0..<width {
                let t = Float(i) / Float(width - 1)
                let value = rgb * (P(0.35, 0.26, 0.41) + P(0.78, 0.9, 0.75) * t) + P(8, 6, 10) * (1 - t)
                for c in 0...2 { pixels.append(UInt8(clamping: Int(value[c]))) }
                pixels.append(255)
            }
        }
        guard let provider = CGDataProvider(data: Data(pixels) as CFData),
              let image = CGImage(width: width, height: colors.count, bitsPerComponent: 8, bitsPerPixel: 32,
                                  bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: .init(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                                  provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
        else { throw CocoaError(.coderInvalidValue) }
        return try TextureResource(image: image, options: .init(semantic: .color, mipmapsMode: .none))
    }

    private(set) var vertices: [Vertex] = []
    private var turn = simd_quatf(angle: 0, axis: [0,1,0])
    private var center = P.zero
    private let light = simd_normalize(P(-0.49, 0.90, 0.35))

    mutating func pose(_ pose: CatPose) {
        vertices.removeAll(keepingCapacity: true)
        turn = simd_quatf(angle: 0.49 * pose.sleep, axis: [0, 1, 0])
        center = P(-0.027, 0, -0.0255) * pose.sleep
        body(pose)
        for i in pose.feet.indices { leg(i, pose) }
        tail(pose)
        face(pose)
    }

    mutating func tri(_ a: P, _ b: P, _ c: P, _ fur: Fur, _ shade: Float) {
        let u = (min(1, max(shade, 0)) * 63 + 0.5) / 64
        let uv = SIMD2(u, 1 - (Float(fur.rawValue) + 0.5) / Fur.count)
        vertices.append(Vertex(point: turn.act(a) + center, uv: uv))
        vertices.append(Vertex(point: turn.act(b) + center, uv: uv))
        vertices.append(Vertex(point: turn.act(c) + center, uv: uv))
    }

    mutating func quad(_ a: P, _ b: P, _ c: P, _ d: P, _ fur: Fur, _ shade: Float) {
        tri(a, b, c, fur, shade)
        tri(a, c, d, fur, shade - 0.024)
    }

    mutating func ribbon(_ a: P, _ b: P, _ c: P, _ width: Float, _ fur: Fur, _ shade: Float) {
        let v = P(0, width, 0)
        tri(a, b - v, b + v, fur, shade)
        tri(b - v, b + v, c, fur, shade)
    }

    // Sweep each section across bone-local axes. The outline tapers at
    // both ends and each face keeps its own normal across the silhouette.
    private mutating func sweep(_ rings: [[P]], band: (Int, Int) -> Fur) {
        let n = rings[0].count
        let centers = rings.map { $0.reduce(P.zero, +) / Float(n) }
        for i in 1..<rings.count {
            for j in 0..<n {
                let k = (j + 1) % n
                let a = rings[i-1][j], b = rings[i-1][k], c = rings[i][k], d = rings[i][j]
                let radial = (a + b + c + d) * 0.25 - (centers[i] + centers[i-1]) * 0.5
                var normal = simd_cross(c - a, d - b)
                if simd_dot(normal, radial) < 0 { normal = -normal }
                normal /= max(1e-8, simd_length(normal))
                let hue = band(i, j)
                let shade = 0.57 + 0.34 * simd_dot(normal, light) - 0.18 * max(0, 1 - a.y * 8)
                if hue == .stripe && n == 12 && i < rings.count - 1 {
                    // A pointed stripe wraps around each convex section.
                    let tip = (c + d) * 0.5
                    tri(a, b, tip, hue, shade)
                    tri(a, tip, d, .base, shade - 0.02)
                    tri(b, c, tip, .base, shade + 0.04)
                } else {
                    tri(a, b, c, hue, shade - 0.055)
                    tri(a, c, d, hue, shade + 0.015)
                }
                if i == 1 { tri(centers[0], a, b, hue, 0.48) }
                if i == rings.count - 1 { tri(centers[i], c, d, hue, 0.69) }
            }
        }
    }

    private static let circle: [P] = (0..<8).map { j in
        let a = Float(j) * .pi / 4
        return P(cos(a), 0, sin(a))
    }

    private func section(_ p: P, _ x: Float, _ z: Float) -> [P] {
        Self.circle.map { p + $0 * P(x, 0, z) }
    }

    private mutating func body(_ p: CatPose) {
        let right = P(cos(1.65 * p.sleep), 0, sin(1.65 * p.sleep))
        let up = simd_normalize(simd_cross(p.shoulder - p.hip, right))
        let lift = 1 + 0.47 * p.sleep + 0.024 * p.breath
        var rings: [[P]] = []
        let spine: [(Float, Float, Float)] = [
            (-0.49, 0.053, 0.062), (-0.36, 0.115, 0.11), (-0.10, 0.142, 0.134),
            (0.14, 0.137, 0.137), (0.34, 0.129, 0.132), (0.54, 0.122, 0.13),
            (0.75, 0.124, 0.134), (1, 0.123, 0.13), (1.24, 0.105, 0.112), (1.37, 0.054, 0.074)
        ]
        for (f, width, h) in spine {
            var center = p.hip + (p.shoulder - p.hip) * f
            center.y += sin(.pi * f) * 0.026 * (1 - 0.22 * p.sleep)
            center.z += p.sleep * (f - 0.5) * (f - 0.5) * 0.053
            center.y += max(0, -f) * p.sit * 0.21
            var ring: [P] = []
            for j in 0..<12 {
                let a = Float(j) * .pi / 6
                let breath = lift * width * cos(a)
                var v = center + right * breath + up * (h * sin(a) * (1 + p.sleep * 0.105))
                v.y = max(0.006, v.y)
                ring.append(v)
            }
            rings.append(ring)
        }
        sweep(rings) { i, j in
            if (8...9).contains(j) && i >= 4 { return .cream }
            if (1...4).contains(j) && [2, 4, 6, 8].contains(i) { return .stripe }
            return .base
        }
        let neck = p.shoulder + P(0, -0.02, 0.036)
        let chin = p.head + P(0, -0.015, -0.015)
        sweep([section(neck, 0.10, 0.095), section((neck+chin)/2, 0.109, 0.105),
               section(chin, 0.081, 0.076)]) { _, j in (1...2).contains(j) ? .cream : .base }
    }

    private mutating func leg(_ i: Int, _ p: CatPose) {
        let front = i < 2
        let side: Float = i.isMultiple(of: 2) ? -1 : 1
        let foot = p.feet[i]
        var upper = (front ? p.shoulder : p.hip) + P(side * (front ? 0.069 : 0.082), 0.024, 0)
        if !front {
            upper += P(0.037, -0.038, 0.104) * p.sleep
        }
        let shape = 1 - p.sleep
        let wrist = foot + P(0, 0.043, -0.018)
        let bend = min(1, max(0, (upper.y - wrist.y) * 5))
        let knee = upper * 0.63 + wrist * 0.37 + P(0, 0, (front ? -0.035 : 0.069) * bend)
        let hock = upper * 0.28 + wrist * 0.72 + P(0, 0, (front ? -0.016 : -0.027) * bend)
        let radius: Float = front ? 0.058 : 0.081
        let haunch: Float = front ? 0.066 : 0.108
        let taper = front ? 0.57 + 0.43 * shape : 1.0
        // Leg cross sections follow the bones, including horizontal reaches.
        // Keep the wrist inside the paw even at the high point of a stride.
        func joint(_ p: P, _ direction: P, _ x: Float, _ z: Float) -> [P] {
            let axis = simd_length_squared(direction) < 1e-10 ? P(0,-1,0) : simd_normalize(direction)
            let side: P = abs(axis.x) > 0.98 ? [0, 1, 0] : [1, 0, 0]
            let binormal = simd_normalize(simd_cross(axis, side))
            let lateral = simd_cross(binormal, axis)
            return Self.circle.map {
                var point = p + lateral * ($0.x * x) + binormal * ($0.z * z)
                point.y = max(0.005, point.y)
                return point
            }
        }
        let thigh = joint(upper, wrist - upper, radius, haunch)
        let jointRing = joint(knee, hock - upper, radius * taper, haunch * taper)
        let heel = joint(hock, wrist - knee, 0.038, 0.040)
        let ankle = joint(wrist, wrist - hock, 0.032, 0.032)
        sweep([thigh, jointRing, heel, ankle,
               section(foot + P(0, 0.026, -0.014), 0.035, 0.035)]) { j, _ in j == 4 ? .cream : .base }
        let paw = foot + P(0, 0, 0.008)
        sweep([section(paw, 0.045, 0.056), section(paw + P(0, 0.032, 0.006), 0.051, 0.064),
               section(paw + P(0, 0.056, -0.006), 0.039, 0.045),
               section(paw + P(0, 0.063, -0.01), 0.018, 0.022)]) { _, _ in .cream }
        for x: Float in [-0.015, 0.015] {
            tri(paw + P(x - 0.003, 0, 0.054), paw + P(x + 0.003, 0, 0.054),
                paw + P(x, 0.032, 0.067), .seam, 0.7)
        }
    }

    private mutating func tail(_ pose: CatPose) {
        let swing = pose.tail, curl = pose.curl
        let root = pose.hip
        let sleeping: [P] = [
            [0.171,0.115,-0.125],[0.241,0.093,-0.079],[0.292,0.074,-0.024],
            [0.306,0.060,0.049],[0.299,0.056,0.114],[0.274,0.055,0.17],
            [0.237,0.047,0.204],[0.176,0.046,0.224],[0.118,0.045,0.233],
            [0.066,0.042,0.234],[0.027,0.04,0.234 + 0.014 * curl],[0.001,0.04,0.233 + 0.02 * curl]
        ]
        var path: [P] = []
        for i in sleeping.indices {
            let f = Float(i) / 11
            let z = -0.073 - 0.261 * f - 0.118 * sin(.pi * f)
            let y = 0.005 + 0.274 * f + 0.057 * sin(2 * .pi * f + 2.8) * f + curl * 0.03 * f
            let up = root + P(swing * 0.146 * f, y, z + curl * 0.046 * f)
            let a = f * 3.48
            let down = root + P(0.145 * (1 - cos(a)), 0.048 - root.y + 0.078 * max(0, 1 - 4 * f), -0.056 - 0.128 * sin(a * 1.5))
            let seated = up + (down - up) * pose.sit
            path.append(seated + (sleeping[i] - seated) * pose.sleep)
        }
        var across = P(1, 0, 0)
        var rings: [[P]] = []
        for i in path.indices {
            let direction = path[min(i+1, path.count-1)] - path[max(i-1, 0)]
            let axis = direction / max(0.00001, simd_length(direction))
            if abs(simd_dot(across, axis)) > 0.985 { across = [0, 1, 0] }
            let normal = simd_cross(across, axis)
            let up = normal / max(1e-6, simd_length(normal))
            across = simd_cross(axis, up)
            let r = min(path[i].y - 0.001, i == 11 ? 0.021 : 0.054 - 0.0013 * Float(i))
            rings.append(Self.circle.map { path[i] + (across * $0.x + up * $0.z) * r })
        }
        sweep(rings) { i, _ in i > 9 ? .cream : i.isMultiple(of: 2) ? .stripe : .base }
    }
}
