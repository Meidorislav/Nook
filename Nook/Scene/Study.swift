import CoreGraphics
import Foundation
import RealityKit
import simd

/// Each item owns a single mesh in meters. Its origin is the center of the
/// footprint at floor level, with the front facing local +Z.
@MainActor
enum Study {
    private typealias Point = SIMD3<Float>

    static func make(_ kind: ItemKind, daylight: Float) throws -> Entity {
        let mesh = StudyMesh(daylight: daylight)
        switch kind {
        case .desk:
            workstation(mesh)
            accessories(mesh)
        case .chair: chair(mesh)
        case .plant: plant(mesh)
        case .bed: bed(mesh)
        case .nightstand: nightstand(mesh)
        case .rug: rug(mesh)
        case .window: throw CocoaError(.coderInvalidValue)
        }
        let model = try mesh.model(name: kind.title)
        model.scale = .init(repeating: kind.scale)
        model.name = kind.title
        return model
    }

    private static func workstation(_ m: StudyMesh) {
        let steel = 0x63627B
        for x: Float in [-0.76, 0.76] {
            m.beam([x, 0.0051, -0.34], [x, 0.70, -0.23], 0.065, steel)
            m.beam([x, 0.0051, 0.34], [x, 0.70, 0.23], 0.065, steel)
            m.box([x, 0.13, 0], [0.05, 0.045, 0.61], steel)
        }
        m.box([0, 0.62, -0.225], [1.54, 0.055, 0.055], 0x303451)
        m.box([0, 0.73, 0], [1.72, 0.08, 0.749], 0xED7E1D, surface: .desk)
        m.box([0, 0.765, 0.3745], [1.71, 0.008, 0.001], 0xFFD87C)

        let graphite = 0x242237
        m.box([-0.06, 0.781, -0.15], [0.32, 0.022, 0.18], graphite)
        m.box([-0.06, 0.90, -0.2], [0.068, 0.22, 0.045], graphite)
        m.box([-0.06, 1.145, -0.1975], [0.92, 0.53, 0.045], 0x202136)
        m.box([-0.06, 1.15, -0.174], [0.88, 0.48, 0.002], 0x24233C)
        m.box([-0.42, 1.15, -0.172], [0.16, 0.48, 0.002], 0x373E5B)
        // Short syntax fragments on the display. They never use system or user content.
        m.emissive = true
        let accents = [0xFF8F80, 0x6CE1E2, 0xFFCC6E, 0xAF98FF]
        for row in 0..<10 {
            let y = 1.345 - Float(row) * 0.042
            let x = -0.30 + Float([0, 1, 2, 1, 2][row % 5]) * 0.035
            let width = Float((row * 3) % 5 + 2) * 0.035
            m.box([x + width/2, y, -0.17], [width, 0.016, 0.002], accents[row % 4])
            let tail = Float((row * 4) % 7 + 1) * 0.035
            m.box([x + width + tail/2 + 0.019, y, -0.17], [tail, 0.016, 0.002], accents[(row+1) % 4])
            if row < 6 {
                m.box([-0.44, y, -0.17], [0.065, 0.012, 0.002], 0xFFB36C)
            }
        }

        m.emissive = false

        // Front intake rings and a tinted side window on the tower.
        m.box([0.57, 0.30, 0.02], [0.30, 0.60, 0.53], graphite)
        m.box([0.417, 0.30, 0.02], [0.006, 0.50, 0.44], 0x294058)
        m.box([0.413, 0.49, 0.02], [0.002, 0.012, 0.35], 0x62CDDC)
        m.emissive = true
        for y: Float in [0.17, 0.43] {
            m.disc([0.57, y, 0.287], 0.119, 0.119, 0x285A76, front: true)
            m.disc([0.57, y, 0.289], 0.105, 0.105, 0x19E8E8, front: true)
            m.disc([0.57, y, 0.291], 0.085, 0.085, 0x173049, front: true)
            m.disc([0.57, y, 0.293], 0.027, 0.027, 0x31607B, front: true)
        }
    }

    private static func accessories(_ m: StudyMesh) {
        m.emissive = false
        m.box([0, 0.774, 0.15], [0.81, 0.008, 0.29], 0x353B5F)
        m.box([-0.095, 0.789, 0.155], [0.45, 0.022, 0.15], 0x20253E)
        for row in 0..<4 {
            for column in 0..<12 {
                if row == 3 && (4...7).contains(column) { continue }
                let space = row == 3 && column == 3
                let x = -0.293 + Float(column) * 0.036 + (space ? 0.072 : 0)
                let z = 0.103 + Float(row) * 0.035
                let accent = (row == 0 && column == 0) || (row >= 2 && column >= 10)
                m.box([x, 0.808, z], [space ? 0.176 : 0.031, 0.016, 0.030], accent ? 0xFF8A38 : 0x8789A0)
            }
        }
        m.box([0.265, 0.796, 0.135], [0.09, 0.036, 0.13], 0x242636)
        m.box([0.265, 0.818, 0.142], [0.077, 0.018, 0.10], 0x41475E)
        m.box([0.265, 0.829, 0.108], [0.009, 0.006, 0.029], 0x161B30)

        let red = 0xF04D32
        m.pot([-0.59, 0.77, 0.225], 0.055, 0.064, 0.15, red)
        m.disc([-0.59, 0.921, 0.225], 0.052, 0.052, 0x592E32)
        for y: Float in [0.815, 0.891] {
            m.box([-0.51, y, 0.225], [0.06, 0.019, 0.02], red)
        }
        m.box([-0.48, 0.853, 0.225], [0.02, 0.093, 0.02], red)
        let metal = 0x343448
        m.box([-0.76, 0.785, -0.22], [0.135, 0.03, 0.16], metal)
        m.beam([-0.76, 0.80, -0.22], [-0.76, 1.345, -0.3], 0.034, metal)
        m.box([-0.64, 1.34, -0.29], [0.32, 0.04, 0.08], metal)
        m.emissive = true
        m.box([-0.64, 1.313, -0.29], [0.30, 0.019, 0.078], 0xFFEB98)
        m.box([-0.64, 1.314, -0.249], [0.30, 0.014, 0.004], 0xFFF9D1)
    }

    private static func chair(_ m: StudyMesh) {
        let base: Point = [0, 0.09, 0]
        for i in 0..<5 {
            let a = Float(i) * 2 * .pi / 5
            let foot = base + Point(0.286 * cos(a), -0.038, 0.286 * sin(a))
            m.beam(base, foot, 0.045, 0x35394B)
            m.box(foot - [0, 0.019, 0], [0.065, 0.066, 0.057], 0x252137)
        }
        m.box([0, 0.26, 0], [0.08, 0.36, 0.08], 0x35394B)
        m.box([0, 0.45, 0], [0.49, 0.047, 0.435], 0x313553)
        m.cushion(center: [0, 0.505, 0], width: 0.54, depth: 0.49, back: false)
        m.beam([0, 0.46, -0.185], [0, 0.65, -0.211], 0.068, 0x373F65)
        m.cushion(center: [0, 0.83, -0.238], width: 0.46, depth: 0.42, back: true)
    }

    private static func plant(_ m: StudyMesh) {
        m.pot(.zero, 0.142, 0.195, 0.418, 0xC84021)
        m.pot([0, 0.39, 0], 0.201, 0.21, 0.05, 0xF56637)
        m.disc([0, 0.441, 0], 0.174, 0.174, 0x55302B)
        // A central spear and four outward-folding leaves. The ridge runs
        // down the leaf instead of meeting all tips in a flat radial fan.
        let leaves: [(bend: Point, tip: Point)] = [
            ([-0.09, 0.96, -0.07], [-0.20, 1.15, -0.19]),
            ([-0.06, 1.14, 0.04], [0.04, 1.43, -0.015]),
            ([0.09, 1.01, -0.10], [0.26, 1.20, -0.26]),
            ([-0.10, 0.96, 0.13], [-0.25, 0.69, 0.26]),
            ([0.14, 0.89, -0.04], [0.26, 0.66, -0.21])
        ]
        for (i, leaf) in leaves.enumerated() {
            let base: Point = [0, 0.42, 0]
            let mid = leaf.bend, tip = leaf.tip
            let side: Point = i == 1 ? [0.082, 0, -0.070] : [0.067, 0.032, -0.046]
            let ridge = mid + (i < 3 ? [0.035, 0.03, 0.05] : [0.04, 0.07, 0.05])
            let pair = [(0x708810, 0xB7D51C), (0x65830C, 0xA5C917), (0x8CB611, 0xC0DB20)][i % 3]
            m.face([base, mid + side, ridge], pair.0, shade: 0.41)
            m.face([mid + side, tip, ridge], pair.0, shade: 0.68)
            m.face([base, ridge, mid - side], pair.1, shade: 0.54)
            m.face([ridge, tip, mid - side], pair.1, shade: 1)
        }
    }

    private static func bed(_ m: StudyMesh) {
        for x: Float in [-0.51, 0.51] {
            for z: Float in [-0.85, 0.85] {
                m.box([x, 0.11, z], [0.084, 0.22, 0.084], 0xD07937)
            }
        }
        m.box([0, 0.27, 0], [1.18, 0.12, 1.9], 0xD97B37)
        m.box([0, 0.43, 0], [1.15, 0.20, 1.88], 0xFFDEB6, surface: .mattress)

        // The pillow swells up from a pinched seam, with uneven ends.
        let seam: [Point] = [
            [-0.43, 0.65, -0.87], [-0.12, 0.61, -0.93], [0.37, 0.65, -0.89],
            [0.45, 0.59, -0.64], [0.41, 0.65, -0.42], [-0.13, 0.60, -0.40],
            [-0.40, 0.64, -0.45], [-0.46, 0.61, -0.62]
        ]
        let center: Point = [0, 0.53, -0.67]
        let top = seam.map { center + ($0 - center) * [0.61, 0.4, 0.52] + [0, 0.18, 0] }
        for i in seam.indices {
            let j = (i + 1) % seam.count
            let a = center + (seam[i] - center) * [0.81, 0, 0.78]
            let b = center + (seam[j] - center) * [0.81, 0, 0.78]
            m.face([a, b, seam[j], seam[i]], 0xF5C4A0, shade: i == 3 ? 0.45 : 0.30)
            m.face([seam[i], seam[j], top[j], top[i]], 0xFFE2B8, shade: [0.71, 0.82, 0.68, 0.55, 0.60, 0.82, 1, 0.90][i])
            m.face([top[i], top[j], [0, 0.78, -0.68]], 0xFFF3CB, shade: i.isMultiple(of: 2) ? 0.93 : 0.84)
        }
        duvet(m)
    }

    private static func duvet(_ m: StudyMesh) {
        // Each section runs from one hanging hem to the other. The last two
        // sections roll over the footboard, keeping a loose, uneven edge.
        let x: [Float] = [-0.66, -0.59, -0.43, -0.16, 0.19, 0.45, 0.59, 0.66]
        let z: [Float] = [-0.30, -0.14, 0.16, 0.48, 0.77, 0.96, 1.02]
        let height: [[Float]] = [
            [0.34, 0.57, 0.63, 0.65, 0.60, 0.64, 0.56, 0.37],
            [0.31, 0.58, 0.685, 0.64, 0.69, 0.62, 0.58, 0.33],
            [0.29, 0.56, 0.60, 0.63, 0.58, 0.64, 0.57, 0.23],
            [0.33, 0.55, 0.62, 0.70, 0.62, 0.59, 0.55, 0.30],
            [0.24, 0.57, 0.60, 0.59, 0.68, 0.61, 0.58, 0.33],
            [0.20, 0.56, 0.57, 0.56, 0.59, 0.58, 0.56, 0.28],
            [0.17, 0.29, 0.34, 0.30, 0.35, 0.32, 0.27, 0.21]
        ]
        func point(_ i: Int, _ j: Int) -> Point {
            let skew: Float = j == 0 ? x[i] * 0.09 : 0
            return [x[i], height[j][i], z[j] + skew]
        }
        func facet(_ a: Point, _ b: Point, _ c: Point) {
            let n = simd_normalize(simd_cross(c - a, b - a))
            let light = simd_dot(n, simd_normalize(Point(-0.74, 0.86, 0.39)))
            m.face([a, c, b], 0x1DC2BC, shade: 0.07 + light * 0.94)
        }
        func hem(_ a: Point, _ b: Point) {
            let drop: Point = [0, 0.017, 0]
            m.face([a, b, b - drop, a - drop], 0x0F7077)
        }
        for j in 1..<z.count {
            for i in 1..<x.count {
                let a = point(i - 1, j - 1), b = point(i, j - 1)
                let c = point(i, j), d = point(i - 1, j)
                if (i + j).isMultiple(of: 2) {
                    facet(a, b, c)
                    facet(a, c, d)
                } else {
                    facet(a, b, d)
                    facet(b, c, d)
                }
                if j == 1 { hem(a, b) }
                if j == z.count - 1 { hem(c, d) }
                if i == 1 { hem(d, a) }
                if i == x.count - 1 { hem(b, c) }
            }
        }
    }

    private static func nightstand(_ m: StudyMesh) {
        for x: Float in [-0.19, 0.19] {
            for z: Float in [-0.19, 0.19] {
                m.box([x, 0.07, z], [0.05, 0.14, 0.05], 0xDF863E)
            }
        }
        m.box([0, 0.34, 0], [0.46, 0.42, 0.46], 0xDC6717)
        m.box([0, 0.34, 0.228], [0.438, 0.40, 0.016], 0xFE891F)
        m.box([0, 0.46, 0.24], [0.144, 0.04, 0.008], 0x834935)
        m.box([0, 0.465, 0.246], [0.13, 0.026, 0.008], 0xF1BB67)
        m.box([0, 0.58, 0], [0.50, 0.06, 0.50], 0xFFAB42, surface: .nightstand)

        m.box([0, 0.632, -0.08], [0.174, 0.044, 0.16], 0x443347)
        m.box([0, 0.756, -0.08], [0.042, 0.204, 0.042], 0x4D3841)
        let bottom: [Point] = [
            [-0.143, 0.84, -0.223], [0.143, 0.84, -0.223],
            [0.143, 0.84, 0.063], [-0.143, 0.84, 0.063]
        ]
        let center: Point = [0, 1.059, -0.08]
        let top = bottom.map { center + ($0 - center) * [0.45, 0, 0.45] }
        m.emissive = true
        for i in bottom.indices {
            let j = (i + 1) % bottom.count
            m.face([bottom[i], bottom[j], top[j], top[i]], i.isMultiple(of: 2) ? 0xFFF886 : 0xFFAC2C)
        }
        m.face(top, 0xFFFED1, shade: 1)
        m.face(top.map { center + ($0 - center) * 0.68 + [0, 0.001, 0] }, 0xFFC536, shade: 1)
    }

    private static func rug(_ m: StudyMesh) {
        m.box([0, 0.01, 0], [1.56, 0.02, 1.24], 0xDE9D65, surface: .rug)
        for side: Float in [-1, 1] {
            for index in 0..<13 {
                let z = Float(index - 6) * 0.094
                m.box([side * 0.815, 0.009, z], [0.07, 0.013, 0.046], 0xFFDDA4)
            }
        }
    }
}

private final class StudyMesh {
    typealias Point = SIMD3<Float>
    private var vertices: [Point] = []
    private var indices: [UInt32] = []
    private var uv: [SIMD2<Float>] = []
    private var palette: [Int: Float] = [:]
    private var pixels: [UInt8] = []

    private let daylight: Float
    private var surface: StudyTexture.Surface?
    var emissive = false

    init(daylight: Float) {
        self.daylight = daylight
    }

    // Each swatch is a dark/light pair. Interpolated U shades the facet.
    private func swatch(_ rgb: Int) -> Float {
        let key = emissive ? rgb | 0x1000000 : rgb
        if let position = palette[key] { return position }
        let position = Float(pixels.count / 4) + 0.5
        let r = Float(rgb >> 16), g = Float((rgb >> 8) & 255), b = Float(rgb & 255)
        let base = SIMD3<Float>(r, g, b)
        let shadow = base * SIMD3<Float>(0.22, 0.23, 0.42) + [4, 3, 10]
        for tint in [shadow, base] {
            let lit = emissive ? tint : StudyTexture.lit(tint, daylight: daylight)
            for channel in 0..<3 {
                pixels.append(UInt8(clamping: Int(lit[channel])))
            }
            pixels.append(255)
        }
        palette[key] = position
        return position
    }

    func face(_ points: [Point], _ rgb: Int, shade: Float = 0.85) {
        let start = UInt32(vertices.count)
        let offset = swatch(rgb)
        for p in points {
            vertices.append(p)
            let value = emissive ? 1 : shade + (p.y - 0.65) * 0.22 + p.x * 0.17 - p.z * 0.10
            let light = min(1, max(0, value))
            uv.append([offset + light * light, 0.5])
        }
        for i in 2..<UInt32(points.count) {
            indices += [start, start + i - 1, start + i]
        }
    }

    func box(_ center: Point, _ size: Point, _ rgb: Int, surface: StudyTexture.Surface? = nil) {
        prism(center, [size.x/2, 0, 0], [0, size.y/2, 0], [0, 0, size.z/2], rgb, surface: surface)
    }

    // A clipped silhouette and a raised center give the upholstery a soft edge.
    func cushion(center: Point, width: Float, depth: Float, back: Bool) {
        let corners: [SIMD2<Float>] = [
            [-0.79, -1], [0.79, -1], [1, -0.80], [1, 0.80],
            [0.79, 1], [-0.79, 1], [-1, 0.80], [-1, -0.80]
        ]
        let color = 0x4365D6
        func ring(_ size: Float, _ offset: Float) -> [Point] {
            corners.map { point in
                let u = width * point.x * size * 0.5
                let v = depth * point.y * size * 0.5
                let p = back ? Point(u, v, offset - v * 0.17) : Point(u, offset, v)
                return center + p
            }
        }
        let lower = ring(0.90, -0.044)
        let seam = ring(1.0, -0.018)
        let edge = ring(1.0, 0.018)
        let top = ring(0.88, 0.046)
        face(lower, color, shade: back ? 0.61 : 0.12)
        for i in corners.indices {
            let j = (i + 1) % corners.count
            let side = 0.46 + 0.18 * corners[i].x + (back ? 0.27 : -0.07) * corners[i].y
            face([lower[i], lower[j], seam[j], seam[i]], color, shade: back ? side + 0.17 : 0.12)
            face([seam[i], seam[j], edge[j], edge[i]], color, shade: side)
            face([edge[i], edge[j], top[j], top[i]], color, shade: side + 0.30)
        }
        face(top, color, shade: 1)
    }

    func beam(_ a: Point, _ b: Point, _ thickness: Float, _ rgb: Int, width: Float? = nil) {
        let axis = simd_normalize(b - a)
        let x = simd_normalize(simd_cross(axis, [0, 0, 1]))
        let z = simd_cross(x, axis)
        prism((a + b)/2, x * ((width ?? thickness)/2), (b - a)/2, z * (thickness/2), rgb)
    }

    private func prism(_ p: Point, _ x: Point, _ y: Point, _ z: Point, _ rgb: Int, surface: StudyTexture.Surface? = nil) {
        let a = p-x-y-z, b = p+x-y-z, c = p+x-y+z, d = p-x-y+z
        let e = p-x+y-z, f = p+x+y-z, g = p+x+y+z, h = p-x+y+z
        let first = uv.count
        face([e,h,g,f], rgb, shade: 1)
        if let surface {
            let left: Float = 0.5, right = Float(StudyTexture.width) - 0.5
            self.surface = surface
            let top: Float = 1.5, bottom = Float(surface.rows) + 0.5
            uv.replaceSubrange(first..., with: [[left, top], [left, bottom], [right, bottom], [right, top]])
        }
        face([a,b,c,d], rgb, shade: 0.1)
        face([d,c,g,h], rgb, shade: 0.56)
        face([b,a,e,f], rgb, shade: 0.49)
        face([a,d,h,e], rgb, shade: 0.27)
        face([c,b,f,g], rgb, shade: 0.74)
    }

    func disc(_ p: Point, _ x: Float, _ y: Float, _ rgb: Int, front: Bool = false) {
        var rim: [Point] = []
        for i in 0..<20 {
            let a = Float(i) * .pi / 10
            let dx = x * cos(a), dy = y * sin(a)
            rim.append(p + (front ? Point(dx, dy, 0) : Point(dx, 0, -dy)))
        }
        face(rim, rgb, shade: 1)
    }

    func pot(_ p: Point, _ bottom: Float, _ top: Float, _ height: Float, _ rgb: Int) {
        var rim: [Point] = []
        let up = Point(0, height, 0)
        for i in 0..<10 {
            let a = Float(i) * .pi / 5
            let b = Float(i + 1) * .pi / 5
            let l = Point(cos(a), 0, -sin(a)), r = Point(cos(b), 0, -sin(b))
            let edge = p + l * top + up
            rim.append(edge)
            let points = [p + l * bottom, p + r * bottom, p + r * top + up, edge]
            face(points, rgb, shade: 0.57 + 0.40 * cos(a + 0.9))
        }
        face(rim, rgb, shade: 1)
    }

    @MainActor
    func model(name: String) throws -> ModelEntity {
        let width = StudyTexture.width, height = 1 + (surface?.rows ?? 0)
        let atlas = StudyTexture.bake(palette: pixels, surface: surface, daylight: daylight)
        guard let provider = CGDataProvider(data: Data(atlas) as CFData),
              let image = CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,
                                  bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: .init(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                                  provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
        else { throw CocoaError(.coderInvalidValue) }
        let texture = try TextureResource(image: image, options: .init(semantic: .color, mipmapsMode: .none))
        var material = UnlitMaterial(applyPostProcessToneMap: false)
        material.color = .init(texture: .init(texture))
        material.faceCulling = .none // Leaves are folded sheets.
        var mesh = MeshDescriptor(name: name)
        mesh.positions = .init(vertices)
        mesh.primitives = .triangles(indices)
        mesh.textureCoordinates = .init(uv.map { SIMD2($0.x / Float(width), 1 - $0.y / Float(height)) })
        return ModelEntity(mesh: try .generate(from: [mesh]), materials: [material])
    }
}
