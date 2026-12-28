import CoreGraphics
import Foundation
import RealityKit
import simd

/// A self-contained scale and picking study for the native renderer.
/// Coordinates below are in meters, with the desk facing local +Z.
@MainActor
enum Study {
    private typealias Point = SIMD3<Float>

    // A quarter turn places the workstation on the left of the default view.
    private static func world(_ p: Point) -> Point { [p.z, p.y, -p.x] }

    private static func bounds(_ name: String, _ lo: Point, _ hi: Point) -> HitBox {
        HitBox(name: name, min: simd_min(world(lo), world(hi)), max: simd_max(world(lo), world(hi)))
    }

    static let boxes = [
        bounds("Monitor", [-0.73, 0.88, -0.69], [0.19, 1.41, -0.645]),
        bounds("Desk", [-1.07, 0.69, -0.845], [0.65, 0.77, -0.095]),
        bounds("Keyboard", [-0.53, 0.78, -0.39], [-0.08, 0.82, -0.24]),
        bounds("Mouse", [0.01, 0.78, -0.40], [0.10, 0.83, -0.27]),
        bounds("Mug", [-0.87, 0.77, -0.31], [-0.69, 0.93, -0.18]),
        bounds("Lamp", [-1.02, 0.77, -0.81], [-0.91, 1.34, -0.61]),
        bounds("Lamp", [-1.01, 1.30, -0.81], [-0.69, 1.37, -0.73]),
        bounds("PC", [0.21, 0, -0.715], [0.51, 0.59, -0.185]),
        bounds("Chair", [-0.89, 0.43, 0.15], [-0.35, 0.54, 0.66]),
        bounds("Chair", [-0.86, 0.54, 0.58], [-0.38, 1.04, 0.72]),
        bounds("Plant", [0.69, 0, -0.60], [1.09, 0.44, -0.20]),
        bounds("Plant", [0.60, 0.44, -0.69], [1.18, 1.43, -0.11]),
        bounds("Floor", [-1.22, -0.15, -1.02], [1.22, 0, 1.02])
    ]

    static func make() throws -> Entity {
        let mesh = StudyMesh()
        floor(mesh)
        workstation(mesh)
        accessories(mesh)
        chair(mesh)
        plant(mesh)
        let model = try mesh.model()
        model.name = "Study"
        model.orientation = simd_quatf(angle: .pi / 2, axis: [0, 1, 0])
        return model
    }

    private static func floor(_ m: StudyMesh) {
        m.box([0, -0.095, 0], [2.44, 0.11, 2.04], 0x9E4837)
        m.box([0, -0.045, 0], [2.44, 0.012, 2.04], 0x713C37)
        m.box([0, -0.02, 0], [2.44, 0.04, 2.04], 0xD78A54, surface: .floor)
        for x: Float in [-0.97, 0.55] {
            for z: Float in [-0.81, -0.13] {
                m.disc([x, 0.003, z], 0.095, 0.063, 0x804039)
            }
        }
    }

    private static func workstation(_ m: StudyMesh) {
        let steel = 0x55607D
        for x: Float in [-0.97, 0.55] {
            m.beam([x, 0, -0.81], [x, 0.70, -0.70], 0.065, steel)
            m.beam([x, 0, -0.13], [x, 0.70, -0.24], 0.065, steel)
            m.box([x, 0.13, -0.47], [0.05, 0.045, 0.61], steel)
        }
        m.box([-0.21, 0.62, -0.695], [1.54, 0.055, 0.055], 0x303451)
        m.box([-0.21, 0.73, -0.47], [1.72, 0.08, 0.75], 0xF9A54C, surface: .desk)
        m.box([-0.21, 0.76, -0.094], [1.72, 0.008, 0.002], 0xFFD87C)

        let graphite = 0x31324A
        m.box([-0.27, 0.781, -0.62], [0.32, 0.022, 0.18], graphite)
        m.box([-0.27, 0.90, -0.67], [0.068, 0.22, 0.045], graphite)
        m.box([-0.27, 1.145, -0.6675], [0.92, 0.53, 0.045], 0x202136)
        m.box([-0.27, 1.15, -0.644], [0.88, 0.48, 0.002], 0x282E47)
        m.box([-0.63, 1.15, -0.642], [0.16, 0.48, 0.002], 0x373E5B)
        // Short syntax fragments on the display. They never use system or user content.
        let accents = [0xFF8F80, 0x6CE1E2, 0xFFCC6E, 0xAF98FF]
        for row in 0..<10 {
            let y = 1.345 - Float(row) * 0.042
            let x = -0.51 + Float([0, 1, 2, 1, 2][row % 5]) * 0.035
            let width = Float((row * 3) % 5 + 2) * 0.035
            m.box([x + width/2, y, -0.640], [width, 0.016, 0.002], accents[row % 4])
            let tail = Float((row * 4) % 7 + 1) * 0.035
            m.box([x + width + tail/2 + 0.019, y, -0.640], [tail, 0.016, 0.002], accents[(row+1) % 4])
            if row < 6 {
                m.box([-0.65, y, -0.640], [0.065, 0.012, 0.002], 0xFFB36C)
            }
        }

        // Front intake rings and a tinted side window on the tower.
        m.box([0.36, 0.30, -0.45], [0.30, 0.58, 0.53], graphite)
        m.box([0.207, 0.30, -0.45], [0.006, 0.50, 0.44], 0x294058)
        m.box([0.203, 0.49, -0.45], [0.002, 0.012, 0.35], 0x62CDDC)
        for y: Float in [0.17, 0.43] {
            m.disc([0.36, y, -0.183], 0.119, 0.119, 0x285A76, front: true)
            m.disc([0.36, y, -0.181], 0.105, 0.105, 0x52FFFF, front: true)
            m.disc([0.36, y, -0.179], 0.085, 0.085, 0x173049, front: true)
            m.disc([0.36, y, -0.177], 0.027, 0.027, 0x31607B, front: true)
        }
    }

    private static func accessories(_ m: StudyMesh) {
        m.box([-0.21, 0.774, -0.32], [0.81, 0.008, 0.29], 0x353B5F)
        m.box([-0.305, 0.789, -0.315], [0.45, 0.022, 0.15], 0x20253E)
        for row in 0..<4 {
            for column in 0..<12 {
                if row == 3 && (4...7).contains(column) { continue }
                let space = row == 3 && column == 3
                let x = -0.503 + Float(column) * 0.036 + (space ? 0.072 : 0)
                let z = -0.367 + Float(row) * 0.035
                let accent = (row == 0 && column == 0) || (row >= 2 && column >= 10)
                m.box([x, 0.808, z], [space ? 0.176 : 0.031, 0.016, 0.030], accent ? 0xFF8A38 : 0x8789A0)
            }
        }
        m.box([0.055, 0.796, -0.335], [0.09, 0.036, 0.13], 0x242636)
        m.box([0.055, 0.818, -0.328], [0.077, 0.018, 0.10], 0x41475E)
        m.box([0.055, 0.829, -0.362], [0.009, 0.006, 0.029], 0x161B30)

        let red = 0xF04D32
        m.pot([-0.80, 0.774, -0.245], 0.055, 0.064, 0.15, red)
        m.disc([-0.80, 0.925, -0.245], 0.052, 0.052, 0x592E32)
        for y: Float in [0.815, 0.891] {
            m.box([-0.72, y, -0.245], [0.06, 0.019, 0.02], red)
        }
        m.box([-0.69, 0.853, -0.245], [0.02, 0.093, 0.02], red)
        let metal = 0x343448
        m.box([-0.97, 0.785, -0.69], [0.135, 0.03, 0.16], metal)
        m.beam([-0.97, 0.80, -0.69], [-0.97, 1.345, -0.77], 0.034, metal)
        m.box([-0.85, 1.34, -0.77], [0.32, 0.04, 0.08], metal)
        m.box([-0.85, 1.313, -0.77], [0.30, 0.019, 0.078], 0xFFEB98)
        m.box([-0.85, 1.314, -0.729], [0.30, 0.014, 0.004], 0xFFF9D1)
    }

    private static func chair(_ m: StudyMesh) {
        let base: Point = [-0.62, 0.09, 0.40]
        for i in 0..<5 {
            let a = Float(i) * 2 * .pi / 5
            let foot = base + Point(0.31 * cos(a), -0.038, 0.31 * sin(a))
            m.beam(base, foot, 0.045, 0x35394B)
            m.box(foot - [0, 0.019, 0], [0.065, 0.066, 0.057], 0x252137)
        }
        m.box([-0.62, 0.26, 0.40], [0.08, 0.36, 0.08], 0x35394B)
        m.box([-0.62, 0.45, 0.4], [0.49, 0.047, 0.435], 0x313553)
        m.cushion(center: [-0.62, 0.505, 0.4], width: 0.54, depth: 0.49, back: false)
        m.beam([-0.62, 0.46, 0.585], [-0.62, 0.85, 0.66], 0.068, 0x373F65)
        m.cushion(center: [-0.62, 0.83, 0.655], width: 0.46, depth: 0.42, back: true)
    }

    private static func plant(_ m: StudyMesh) {
        let center: Point = [0.89, 0, -0.40]
        m.pot(center, 0.142, 0.195, 0.418, 0xCF4F37)
        m.pot(center + [0, 0.39, 0], 0.201, 0.21, 0.05, 0xF06A40)
        m.disc(center + [0, 0.441, 0], 0.178, 0.178, 0x63373B)
        let tips: [Point] = [
            [-0.17, 1.15, -0.33], [0.04, 1.43, -0.08], [0.32, 1.22, 0.04],
            [-0.17, 0.85, -0.31], [0.28, 0.84, 0.25], [0.08, 1.01, 0.33]
        ]
        for (i, tip) in tips.enumerated() {
            let base = center + [0, 0.42, 0]
            let side = simd_normalize(Point(1, i.isMultiple(of: 2) ? -0.24 : 0.24, 0.45)) * 0.099
            let mid = base + (center + tip - base) * 0.66 + [0, 0.09, 0]
            let ridge = mid + [0, 0.06, 0.009]
            let pair = [(0x50902F, 0xA6CC35), (0x417D37, 0x7EB735), (0x759E16, 0xBBDE37)][i % 3]
            m.face([base, mid + side, ridge], pair.0)
            m.face([mid + side, center + tip, ridge], pair.0)
            m.face([base, ridge, mid - side], pair.1)
            m.face([ridge, center + tip, mid - side], pair.1)
        }
    }
}

/// One opaque mesh and one palette and wood texture for the entire static study.
/// Each swatch is a dark/light pair. Interpolated U coordinates shade each facet.
private final class StudyMesh {
    typealias Point = SIMD3<Float>
    private var vertices: [Point] = []
    private var indices: [UInt32] = []
    private var uv: [SIMD2<Float>] = []
    private var palette: [Int: Float] = [:]
    private var pixels: [UInt8] = []

    private func swatch(_ rgb: Int) -> Float {
        if let position = palette[rgb] { return position }
        let position = Float(pixels.count / 4) + 0.5
        let r = Float(rgb >> 16), g = Float((rgb >> 8) & 255), b = Float(rgb & 255)
        pixels += [UInt8(r * 0.51), UInt8(g * 0.46), UInt8(b * 0.60 + 10), 255]
        pixels += [UInt8(r), UInt8(g), UInt8(b), 255]
        palette[rgb] = position
        return position
    }

    func face(_ points: [Point], _ rgb: Int, shade: Float = 0.85) {
        let start = UInt32(vertices.count)
        let offset = swatch(rgb)
        for p in points {
            vertices.append(p)
            let value = shade + (p.y - 0.5) * 0.18 + p.x * 0.21 - p.z * 0.08
            uv.append([offset + min(1, max(0, value)), 0.5])
        }
        for i in 2..<UInt32(points.count) {
            indices += [start, start + i - 1, start + i]
        }
    }

    enum Surface { case floor, desk }

    func box(_ center: Point, _ size: Point, _ rgb: Int, surface: Surface? = nil) {
        prism(center, [size.x/2, 0, 0], [0, size.y/2, 0], [0, 0, size.z/2], rgb, surface: surface)
    }

    // A clipped silhouette and a raised center give the upholstery a soft edge.
    func cushion(center: Point, width: Float, depth: Float, back: Bool) {
        let corners: [SIMD2<Float>] = [
            [-0.79, -1], [0.79, -1], [1, -0.80], [1, 0.80],
            [0.79, 1], [-0.79, 1], [-1, 0.80], [-1, -0.80]
        ]
        let color = 0x5279E5
        func ring(_ size: Float, _ offset: Float) -> [Point] {
            corners.map { point in
                let u = width * point.x * size * 0.5
                let v = depth * point.y * size * 0.5
                let p = back ? Point(u, v, v * 0.17 - offset) : Point(u, offset, v)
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

    private func prism(_ p: Point, _ x: Point, _ y: Point, _ z: Point, _ rgb: Int, surface: Surface? = nil) {
        let a = p-x-y-z, b = p+x-y-z, c = p+x-y+z, d = p-x-y+z
        let e = p-x+y-z, f = p+x+y-z, g = p+x+y+z, h = p-x+y+z
        let first = uv.count
        face([e,h,g,f], rgb, shade: 1)
        if let surface {
            let left: Float = 0.5, right = Float(StudyTexture.width) - 0.5
            let top = surface == .floor ? 1.5 : Float(StudyTexture.floorRows) + 1.5
            let bottom = top + Float(surface == .floor ? StudyTexture.floorRows : StudyTexture.deskRows) - 1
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
    func model() throws -> ModelEntity {
        let width = StudyTexture.width, height = StudyTexture.height
        let atlas = StudyTexture.bake(palette: pixels)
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
        var mesh = MeshDescriptor(name: "Workstation")
        mesh.positions = .init(vertices)
        mesh.primitives = .triangles(indices)
        mesh.textureCoordinates = .init(uv.map { SIMD2($0.x / Float(width), 1 - $0.y / Float(height)) })
        return ModelEntity(mesh: try .generate(from: [mesh]), materials: [material])
    }
}
