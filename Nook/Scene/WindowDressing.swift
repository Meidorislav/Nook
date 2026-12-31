import CoreGraphics
import Foundation
import Metal
import RealityKit
import simd

/// Both accessories live in the opening's local axes. The complete pair
/// uses one draw, including the cord and its bulbs.
@MainActor
final class WindowDressing {
    let root = Entity()
    private let mesh: LowLevelMesh?
    private var art = WindowWeave()
    private let curtains, lights: Bool
    private var previousTime: TimeInterval?
    private var previousClosed = false
    private var previousMode = -1
    private var previousBrightness: Float = 1
    var hovered: RoomSwitches.WindowControl?
    private var previousHover: RoomSwitches.WindowControl?
    private var previousSky: Atmosphere?
    private(set) var travel: Float = 0

    init(curtains: Bool, lights: Bool) throws {
        self.curtains = curtains
        self.lights = lights
        root.name = "Window dressing"
        guard curtains || lights else { mesh = nil; return }
        art.draw(curtains: curtains, lights: lights, travel: 0, mode: 0, sky: Atmosphere(), time: 0)
        let count = art.vertices.count
        let surface = try LowLevelMesh(descriptor: .init(vertexCapacity: count, vertexAttributes: [
            .init(semantic: .position, format: .float3, offset: 0),
            .init(semantic: .uv0, format: .float2, offset: 16)
        ], vertexLayouts: [.init(bufferIndex: 0, bufferStride: MemoryLayout<WindowWeave.Vertex>.stride)],
        indexCapacity: count, indexType: .uint16))
        surface.withUnsafeMutableIndices { bytes in
            let indices = bytes.bindMemory(to: UInt16.self)
            for i in indices.indices { indices[i] = UInt16(i) }
        }
        surface.parts.replaceAll([.init(indexCount: count, bounds: .init(min: [-1.25, -0.74, 0],
                                                                       max: [1.25, 0.74, 0.09]))])
        mesh = surface
        var fabric = UnlitMaterial(applyPostProcessToneMap: false)
        fabric.color = .init(texture: .init(try Self.palette.get()))
        fabric.faceCulling = .none
        root.addChild(ModelEntity(mesh: try MeshResource(from: surface), materials: [fabric]))
        art.upload(to: surface)
    }

    private static let palette = Result { try WindowWeave.palette() }

    func animate(closed: Bool, mode: Int, sky: Atmosphere, time: TimeInterval, brightness: Float = 1) {
        guard let mesh else { return }
        let delta = time - (previousTime ?? time)
        // A paused clock can still receive a user command. Apply it in one
        // frame, but preserve an in-progress pull if the clock simply stops.
        if previousTime == nil || (delta <= 0 && closed != previousClosed) {
            travel = closed ? 1 : 0
        } else {
            let distance = Float(max(0, delta)) / 0.58
            travel = closed ? min(1, travel + distance) : max(0, travel - distance)
        }
        let moving = curtains || (lights && mode == 1)
        if previousClosed == closed && previousMode == mode && previousHover == hovered &&
            previousBrightness == brightness &&
            (!moving || delta == 0) && (!curtains || previousSky == sky) {
            previousTime = time
            return
        }
        previousTime = time
        previousClosed = closed
        previousMode = mode
        previousBrightness = brightness
        previousHover = hovered
        previousSky = sky
        art.draw(curtains: curtains, lights: lights, travel: travel, mode: mode, sky: sky, time: Float(time),
                 hovered: hovered, brightness: brightness)
        art.upload(to: mesh)
    }
}

/// A fixed topology lets the hem sway while the top stays on the rail.
/// Adjacent rows in the palette are day, sunset and night versions of the
/// same fabric. Bilinear sampling follows the continuous solar blend.
struct WindowWeave {
    typealias Point = SIMD3<Float>
    struct Vertex: Equatable {
        let point: Point
        let uv: SIMD2<Float>
    }
    private var highlight: Float = 0
    private(set) var vertices: [Vertex] = []

    private static let ramps: [(Int, Int)] = [
        (0xB45B50, 0xFFF4BB), (0x772E48, 0xFFBD74), (0x241948, 0x9884BD),
        (0x8B3A3B, 0xF99E58), (0x7C2448, 0xFE8457), (0x211638, 0x765394),
        (0x17142B, 0x74526B), (0xA95422, 0xFFFFB3), (0xD43A47, 0xFFACC3),
        (0x087897, 0x95FFF7), (0x7365D8, 0xDBCCFF)
    ]

    @MainActor static func palette() throws -> TextureResource {
        let width = 64
        var pixels: [UInt8] = []
        for (start, end) in ramps {
            for i in 0..<width {
                for shift in [16, 8, 0] {
                    let a = start >> shift & 255, b = end >> shift & 255
                    pixels.append(UInt8(a + (b - a) * i / (width - 1)))
                }
                pixels.append(255)
            }
        }
        guard let data = CGDataProvider(data: Data(pixels) as CFData),
              let image = CGImage(width: width, height: ramps.count, bitsPerComponent: 8, bitsPerPixel: 32,
                                  bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: .init(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                                  provider: data, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
        else { throw CocoaError(.coderInvalidValue) }
        return try TextureResource(image: image, options: .init(semantic: .color, mipmapsMode: .none))
    }

    @MainActor func upload(to mesh: LowLevelMesh) {
        precondition(vertices.count == mesh.vertexCapacity)
        mesh.replaceUnsafeMutableBytes(bufferIndex: 0) { bytes in
            vertices.withUnsafeBytes { bytes.copyMemory(from: $0) }
        }
    }

    private func vertex(_ point: Point, _ row: Float, _ light: Float) -> Vertex {
        Vertex(point: point, uv: [(0.5 + 63 * min(1, max(0, light + highlight))) / 64,
                                1 - (row + 0.5) / Float(Self.ramps.count)])
    }

    private mutating func quad(_ a: Vertex, _ b: Vertex, _ c: Vertex, _ d: Vertex) {
        vertices.append(a)
        vertices.append(b)
        vertices.append(c)
        vertices.append(a)
        vertices.append(c)
        vertices.append(d)
    }

    mutating func draw(curtains: Bool, lights: Bool, travel: Float, mode: Int, sky: Atmosphere, time: Float,
                       hovered: RoomSwitches.WindowControl? = nil, brightness: Float = 1) {
        vertices.removeAll(keepingCapacity: true)
        highlight = hovered == .curtains ? 0.18 : 0
        if curtains {
            let pull = travel * travel * (3 - 2 * travel)
            for side: Float in [-1, 1] {
                panel(side: side, pull: pull, warm: lights && mode != 2 ? brightness : 0, sky: sky, time: time)
            }
        }
        highlight = hovered == .lights ? 0.24 : 0
        if lights { garland(mode: mode, time: time, brightness: brightness) }
    }

    // Each grid point is shared by up to four adjacent pleats. Its fold
    // and hem never change, even while the curtain moves or the light shifts.
    private struct Pleat {
        let u, t, width, bow, y, z: Float
    }

    private static let pleats: [[Pleat]] = [-1, 1].map { (side: Float) in
        let rows: [Float] = [0, 0.045, 0.24, 0.43, 0.57, 0.61, 0.78, 0.92, 0.95, 1]
        let widths: [Float] = [0.30, 0.30, 0.25, 0.195, 0.15, 0.15, 0.21, 0.27, 0.28, 0.29]
        var grid: [Pleat] = []
        for (row, t) in rows.enumerated() {
            for column in 0...20 {
                let u = Float(column) / 20
                let fold = u * 10 * .pi + t * 0.55 * sin(u * 7 + side)
                let y = 0.734 - t * (1.42 + 0.018 * sin(fold) + 0.01 * sin(8 * u + side))
                let bow = sin(11 * u) * sin(.pi * u) * sin(4 * t + side)
                grid.append(Pleat(u: u, t: t, width: widths[row], bow: bow,
                                  y: y, z: 0.067 + 0.008 * cos(fold)))
            }
        }
        return grid
    }

    private var points = [Point](repeating: .zero, count: 210)

    private mutating func panel(side: Float, pull: Float, warm: Float, sky: Atmosphere, time: Float) {
        let grid = Self.pleats[side < 0 ? 0 : 1]
        let phase = sky.gold + 2 * sky.night
        let gust = time * 1.32 + side
        let amplitude = (0.008 + 0.035 * sky.wind) * (1 - pull)
        let light = warm * 0.40 * sky.night
        for (i, p) in grid.enumerated() {
            let flutter = amplitude * p.t * p.t * sin(gust + p.u * 1.7 + p.t)
            let span = p.width * (1 - pull) + 1.225 * pull
            let x = 1.23 - span * p.u - flutter * (0.3 + 0.7 * p.u) + 0.021 * pull * p.bow
            points[i] = [side * x, p.y, p.z + flutter * 0.06]
        }
        for row in 0..<9 {
            let trim: Float = row == 7 || row == 0 ? 3 : 0
            let palette = phase + trim
            func point(_ column: Int, _ j: Int, _ shade: Float) -> Vertex {
                let index = j * 21 + column
                let t = grid[index].t
                let spill = light * max(0, 1 - t * 2.4)
                let sash: Float = row == 4 ? 0.34 * (1 - pull) : 0
                let value = shade + 0.08 * t + 0.5 * spill - sash
                return vertex(points[index], palette - spill, value)
            }
            for column in 0..<20 {
                let shade: Float = [0.86, 0.54, 0.37, 0.72][column % 4]
                let a = point(column, row, shade), b = point(column, row + 1, shade)
                let c = point(column + 1, row + 1, shade + 0.07), d = point(column + 1, row, shade + 0.07)
                quad(a, b, c, d)
            }
        }
    }

    private mutating func garland(mode: Int, time: Float, brightness: Float) {
        func wire(_ i: Int) -> Point {
            let t = Float(i % 12) / 12
            return [Float(i) * 0.10 - 1.20, 0.73 - 0.14 * 4 * t * (1 - t), 0.081]
        }
        for i in 0..<24 {
            let a = wire(i), b = wire(i + 1)
            let drop: Point = [0, 0.012, 0]
            quad(vertex(a, 6, 0), vertex(a - drop, 6, 0.5), vertex(b - drop, 6, 0.5), vertex(b, 6, 0))
            guard !i.isMultiple(of: 2) else { continue }
            let right: Point = [0.014, 0, 0]
            let base = a - Point(0, 0.032, 0)
            quad(vertex(a - right, 6, 0.6), vertex(base - right, 6, 0.1),
                 vertex(base + right, 6, 0.3), vertex(a + right, 6, 0.8))
            let row = mode == 2 ? 6 : mode == 1 ? Float(7 + (i / 2) % 4) : 7
            let wave: Float = mode == 1 ? 0.88 + 0.12 * sin(time * 2.6 + Float(i)) : 1
            let pulse = mode == 2 ? 1 : wave * brightness
            let center = base - Point(0, 0.029, -0.003)
            let core = vertex(center + Point(0, 0.008, 0.005), row, pulse)
            func rim(_ j: Int) -> Vertex {
                let a = Float(j) * .pi / 4
                let edge = center + Point(0.032 * cos(a), 0.035 * sin(a), 0)
                return vertex(edge, row, pulse * (0.73 + 0.19 * sin(a)))
            }
            for j in 0..<8 { vertices.append(contentsOf: [core, rim(j), rim(j + 1)]) }
        }
    }
}
