import CoreGraphics
import Foundation
import RealityKit
import simd

final class StudyMesh {
    typealias Point = SIMD3<Float>
    private(set) var vertices: [Point] = []
    private(set) var indices: [UInt32] = []
    private var uv: [SIMD2<Float>] = []
    private(set) var faces: [Facet] = []
    private(set) var topStart: Int?
    struct Facet {
        let range: Range<Int>
        let color: Point
        let shade: Float
        let emissive: Bool
    }
    enum Joint: String {
        case leaves = "Leaves"
        case rotor = "Fan blades"
        case ring = "Fan light"
        case record = "Record"
        case tonearm = "Tonearm"
        case indicator = "Play light"
    }

    private struct Part {
        let name: String
        let pivot: Point
        let vertex, index: Int
    }
    private var parts: [Part] = []

    /// Finish the fixed geometry first. Moving parts share the same atlas and
    /// rest-pose shadow caster, but rotate about their own local pivots.
    func startPart(_ joint: Joint, at pivot: Point) {
        parts.append(Part(name: joint.rawValue, pivot: pivot, vertex: vertices.count, index: indices.count))
    }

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
        let color = Point(Float(rgb >> 16), Float((rgb >> 8) & 255), Float(rgb & 255))
        faces.append(Facet(range: vertices.count..<(vertices.count + points.count), color: color,
                           shade: shade, emissive: emissive))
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
        let piping = ring(1.0, 0.012)
        let edge = ring(1.0, 0.018)
        let top = ring(0.88, 0.046)
        face(lower, color, shade: back ? 0.61 : 0.12)
        for i in corners.indices {
            let j = (i + 1) % corners.count
            let side = 0.46 + 0.18 * corners[i].x + (back ? 0.27 : -0.07) * corners[i].y
            face([lower[i], lower[j], seam[j], seam[i]], color, shade: back ? side + 0.17 : 0.12)
            face([seam[i], seam[j], piping[j], piping[i]], color, shade: side)
            face([piping[i], piping[j], edge[j], edge[i]], 0x7691E8, shade: 0.88)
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
            topStart = first
            let top: Float = 1.5, bottom = Float(surface.rows) + 0.5
            uv.replaceSubrange(first..., with: [[left, top], [left, bottom], [right, bottom], [right, top]])
        }
        face([a,b,c,d], rgb, shade: 0.1)
        face([d,c,g,h], rgb, shade: 0.56)
        face([b,a,e,f], rgb, shade: 0.49)
        face([a,d,h,e], rgb, shade: 0.27)
        face([c,b,f,g], rgb, shade: 0.74)
    }

    func wheel(_ p: Point, radius: Float, depth: Float, rgb: Int) {
        let z = Point(0, 0, depth / 2)
        for i in 0..<12 {
            let a = Float(i) * .pi / 6, b = Float(i + 1) * .pi / 6
            let l = p + Point(cos(a), sin(a), 0) * radius
            let r = p + Point(cos(b), sin(b), 0) * radius
            face([l-z, l+z, r+z, r-z], rgb, shade: 0.55 + 0.31 * sin(a))
        }
        disc(p + z, radius, radius, rgb, front: true)
        disc(p - z, radius, radius, rgb, front: true)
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
    func model(name: String, children: [RoomItem], lighting: SurfaceLight? = nil) throws -> ModelEntity {
        let width = StudyTexture.width
        let (atlas, uv) = snapshot.bake(children: children, lighting: lighting)
        let height = atlas.count / (width * 4)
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
        let fixed = Part(name: name, pivot: .zero, vertex: 0, index: 0)
        let end = Part(name: "", pivot: .zero, vertex: vertices.count, index: indices.count)
        func build(_ part: Part, until next: Part) throws -> ModelEntity {
            let range = part.vertex..<next.vertex
            var mesh = MeshDescriptor(name: part.name)
            mesh.positions = .init(range.count == vertices.count ? vertices : vertices[range].map { $0 - part.pivot })
            let triangles = part.index..<next.index
            let local = triangles.count == indices.count ? indices : indices[triangles].map { $0 - UInt32(part.vertex) }
            mesh.primitives = .triangles(local)
            mesh.textureCoordinates = .init(uv[range].map { SIMD2($0.x / Float(width), 1 - $0.y / Float(height)) })
            let model = ModelEntity(mesh: try .generate(from: [mesh]), materials: [material])
            model.name = part.name
            model.position = part.pivot
            return model
        }
        let model = try build(fixed, until: parts.first ?? end)
        for (part, next) in zip(parts, parts.dropFirst() + [end]) {
            model.addChild(try build(part, until: next))
        }
        return model
    }

    var snapshot: StudyAtlas {
        StudyAtlas(vertices: vertices, uv: uv, faces: faces, topStart: topStart,
                   pixels: pixels, daylight: daylight, surface: surface)
    }
}

/// Immutable copy-on-write inputs for lighting an existing mesh off the main thread.
struct StudyAtlas: Sendable {
    let vertices: [SIMD3<Float>]
    let uv: [SIMD2<Float>]
    let faces: [StudyMesh.Facet]
    let topStart: Int?
    let pixels: [UInt8]
    let daylight: Float
    let surface: StudyTexture.Surface?

    func bake(children: [RoomItem], lighting: SurfaceLight?) -> ([UInt8], [SIMD2<Float>]) {
        let width = StudyTexture.width
        var atlas = StudyTexture.bake(palette: pixels, surface: surface, daylight: lighting?.light.strength ?? daylight,
                                      children: children, lighting: lighting)
        var uv = self.uv
        if let lighting {
            if let surface, let topStart {
                // Inset the painted top by half a pixel to keep MSAA edge
                // samples within the atlas on long, grazing silhouettes.
                for i in topStart..<(topStart + 4) {
                    uv[i].x = min(Float(width) - 1, max(1, uv[i].x))
                    uv[i].y = min(Float(surface.rows), max(2, uv[i].y))
                }
            }
            lighting.adjustEmission(self, pixels: &atlas)
            lighting.paint(self, pixels: &atlas, coordinates: &uv)
        }
        return (atlas, uv)
    }
}
