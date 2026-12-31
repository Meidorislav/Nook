import CoreGraphics
import Foundation
import RealityKit
import simd

/// One mesh per receiving surface. The shared first texture row holds flat
/// swatches for cut edges, the window reveal and the stepped wooden frame.
struct Shell {
    typealias Point = SIMD3<Float>
    static let width = 256
    private let height: Int
    private var vertices: [Point] = []
    private var uv: [SIMD2<Float>] = []
    private var indices: [UInt32] = []
    private(set) var pixels: [UInt8]
    private let light: Daylight

    private init(height: Int, light: Daylight) {
        self.height = height
        self.light = light
        pixels = Array(repeating: 255, count: (height + 1) * Self.width * 4)
    }

    @MainActor static func floor(_ light: Daylight) throws -> Entity {
        try floorMesh(light).model("Floor")
    }

    static func floorMesh(_ light: Daylight) -> Shell {
        var shell = Shell(height: width, light: light)
        let s = RoomLayout.halfSize
        shell.paint { u, v in light.floor(x: (2 * u - 1) * s, z: (2 * v - 1) * s) }
        shell.panel([-s, 0, -s], [-s, 0, s], [s, 0, s], [s, 0, -s],
                    from: [0, 0], to: [1, 1])
        shell.box([0, -0.07, 0], [2*s, 0.14, 2*s], 0xB55B26, mapped: .top)
        shell.box([0, -0.148, 0], [2*s - 0.05, 0.018, 2*s - 0.05], 0x8B452F)
        return shell
    }

    static func wallMesh(_ wall: Wall, light: Daylight, depth: Float = 0.09) -> Shell {
        var shell = Shell(height: 164, light: light)
        let s = RoomLayout.halfSize, h = RoomLayout.wallHeight
        let opening = light.windows.first { $0.wall == wall }
        shell.paint { a, b in
            let u = (2 * a - 1) * s, y = (1 - b) * h
            return light.plaster(wall, horizontal: u, height: y)
        }

        // Local +X runs toward the corner on the left wall, away on the right.
        // A 2.5 m opening plus its trim fits at most once on each 4.2 m wall.
        if let window = opening {
            let center = wall == .left ? -window.offset : window.offset
            let l = center - window.width / 2, r = center + window.width / 2
            let b = window.sill, t = b + window.kind.height
            shell.section(-s, l, 0, h)
            shell.section(r, s, 0, h)
            shell.section(l, r, 0, b)
            shell.section(l, r, t, h)
            shell.frame(center, b, window.width, window.kind.height, depth: depth)
        } else {
            shell.section(-s, s, 0, h)
        }
        return shell
    }

    static func cornerMesh(_ light: Daylight) -> Shell {
        let s = RoomLayout.halfSize, h = RoomLayout.wallHeight
        var corner = Shell(height: 1, light: light)
        corner.box([s + 0.07, h / 2, -0.07], [0.14, h, 0.14], 0xEEAF75)
        return corner
    }

    @MainActor static func wall(_ wall: Wall, light: Daylight, depth: Float = 0.09) throws -> Entity {
        let s = RoomLayout.halfSize
        let model = try wallMesh(wall, light: light, depth: depth).model(wall.rawValue)
        model.position = wall == .left ? [-s, 0, 0] : [0, 0, -s]
        if wall == .left {
            model.orientation = simd_quatf(angle: .pi / 2, axis: [0, 1, 0])
            let corner = cornerMesh(light)
            model.addChild(try corner.model("Corner"))
        }
        return model
    }

    private mutating func section(_ a: Float, _ b: Float, _ l: Float, _ h: Float) {
        let span = RoomLayout.halfSize * 2, height = RoomLayout.wallHeight
        panel([a, h, 0], [a, l, 0], [b, l, 0], [b, h, 0],
              from: [a/span + 0.5, 1 - h/height], to: [b/span + 0.5, 1 - l/height])
        box([(a+b)/2, (l+h)/2, -0.07], [b-a, h-l, 0.14], 0xEBA454, mapped: .front)
    }

    private mutating func frame(_ x: Float, _ y: Float, _ w: Float, _ h: Float, depth: Float) {
        for sign: Float in [-1, 1] {
            let edge = x + sign * (w / 2 + 0.02)
            box([edge, y + h/2, -0.035], [0.105, h + 0.11, 0.10], 0x734957)
            box([edge - sign * 0.035, y + h/2, 0.017], [0.035, h, 0.035], 0xFFD49D)
            box([x, y + h/2 + sign * (h/2 + 0.018), -0.031], [w, 0.085, 0.10], 0x7A5357)
        }
        box([x, y - 0.0325, (depth - 0.04) / 2], [w + 0.17, 0.065, depth + 0.04], 0xFFE0AF)
        box([x, y + h/2, 0.012], [0.074, h, 0.068], 0x956464)
        box([x - 0.019, y + h/2, 0.051], [0.034, h, 0.015], 0xFFDB94)
        box([x, y + 0.99, 0.016], [w, 0.042, 0.038], 0x7B5151)
        box([x, y + 1.003, 0.037], [w, 0.012, 0.008], 0xFFCE8D)
        box([x, y + h/2 - 0.04, 0.07], [0.09, 0.16, 0.04], 0xBD7940)
    }

    /// The print, paper edge and four pieces of tape form a single movable object.
    @MainActor static func poster(_ light: Daylight, item: RoomItem) throws -> Entity {
        try posterMesh(light, item: item).model(ItemKind.poster.title)
    }

    static func posterMesh(_ light: Daylight, item: RoomItem) -> Shell {
        var paper = Shell(height: 288, light: light)
        let x: Float = 0.50, y: Float = 0.60
        paper.paint { a, b in
            let ink = printColor(x: (a - 0.5) * 1.06, y: (0.5 - b) * 1.26, theme: light.switches.appearance.theme)
            let fade = 0.97 + 0.035 * sin(18 * a + 8 * b) * cos(15 * b) - 0.09 * b
            let side = (a - 0.5) * 2 * x
            let offset = item.wall == .left ? Point(0.01, 0, -side) : Point(side, 0, 0.01)
            let p = item.position + offset + Point(0, (0.5 - b) * 2 * y, 0)
            return (light.illuminate(ink, at: p, sunScale: 0.55) + ink * (0.22 * (1 - light.strength))) * fade
        }
        paper.box([0, 0, 0.006], [2*x, 2*y, 0.009], 0xA45B39, mapped: .front)
        paper.panel([-x,y,0.011], [-x,-y,0.011], [x,-y,0.011], [x,y,0.011],
                    from: [0,0], to: [1,1])
        for sx: Float in [-1, 1] {
            for sy: Float in [-1, 1] {
                let center = Point(sx * 0.469, sy * 0.567, 0.014)
                let long = Point(sx * 0.059, -sy * 0.063, 0)
                let short = Point(sx * 0.024, sy * 0.023, 0)
                let start = center - long - short, end = center + long + short
                let strip = [start, center - long + short, end, center + long - short]
                paper.write(Point(254, 192, 68) * (0.58 + 0.42 * light.strength), at: 240)
                paper.quad(sx != sy ? strip : Array(strip.reversed()))
                paper.uv += Array(repeating: [240.5, 0.5], count: 4)
            }
        }
        return paper
    }

    /// Print in local paper coordinates, so the ink and tape stay with the
    /// poster when it is lowered, rotated to the other wall or relit.
    private static func printColor(x: Float, y: Float, theme: RoomTheme) -> Point {
        let dx = abs(x), dy = abs(y)
        if dx > 0.49 || dy > 0.59 { return [246, 202, 165] }
        if theme == .coastal {
            // Three offset breakers, the crest of each picked out in foam.
            for layer in 0..<3 {
                let t = Float(layer)
                let wave = y + 0.42 - 0.19 * t - 0.091 * sin(7.5 * x + 1.8 * t)
                if wave < -0.033 { return Point(18, 68, 109) + Point(3, 43, 26) * t }
                if wave < 0 { return [239, 230, 186] }
            }
            if (x + 0.19) * (x + 0.19) + (y - 0.265) * (y - 0.265) < 0.031 { return [249, 87, 43] }
            for i in 0..<2 {
                let u = abs(x - 0.12 - 0.17 * Float(i)), v = y - 0.18 - 0.135 * Float(i)
                if u < 0.115 && abs(v - u * 0.54) < 0.018 { return [25, 55, 96] }
            }
            return [254, 195, 91]
        }
        if theme == .sakura {
            // A snow line, layered foothills and a plum branch crossing the sun.
            let slope = abs(x - 0.085)
            if y < -0.47 + abs(x) * 0.53 { return [61, 43, 101] }
            if y < -0.43 + abs(x + 0.24) * 0.40 { return [111, 58, 123] }
            if y < min(0.095, 0.17 - slope) {
                if y > -0.048 + sin(x * 49) * 0.032 { return [250, 230, 184] }
                return x < 0.1 - y * 0.35 ? [115, 93, 161] : [63, 70, 138]
            }
            let branch = y + 0.68 * x - 0.15
            if x < 0 && abs(branch) < -0.08 * x { return [89, 46, 80] }
            for i in 0...4 {
                let a = Float(i)
                let u = x + a * 0.102, v = y - a * 0.068 - (i.isMultiple(of: 2) ? 0.19 : 0.092)
                let r = u*u + v*v
                if r < 0.00062 { return [255, 195, 83] }
                if r < 0.0058 + 0.002 * cos(5 * atan2(v, u)) { return [242, 87, 112] }
            }
            if (x - 0.16) * (x - 0.16) + (y - 0.193) * (y - 0.193) < 0.045 { return [239, 73, 62] }
            return [255, 201, 168]
        }
        if y < -0.39 + 0.11 * x { return [42, 63, 117] }
        let column = floorf((x + 0.55) * 7)
        if y < -0.18 + 0.15 * sin(11 * column) {
            let lit = (x * 15).remainder(dividingBy: 1).magnitude < 0.24
                && (y * 11).remainder(dividingBy: 1).magnitude < 0.24
            return lit ? [244, 179, 110] : [51, 82, 162]
        }
        let a = x - 0.12, b = y - 0.24
        if a*a + b*b < 0.033 { return [228, 70, 21] }
        return cos(13 * atan2(b, a)) > 0 ? [253, 135, 47] : [255, 194, 80]
    }

    private mutating func paint(_ sample: (Float, Float) -> Point) {
        for row in 0..<height {
            for column in 0..<Self.width {
                let rgb = sample(Float(column) / Float(Self.width-1), Float(row) / Float(height-1))
                write(rgb, at: Self.width * (row + 1) + column)
            }
        }
    }

    private mutating func write(_ rgb: Point, at pixel: Int) {
        for c in 0...2 { pixels[pixel * 4 + c] = UInt8(clamping: Int(rgb[c])) }
    }

    private mutating func quad(_ points: [Point]) {
        let n = UInt32(vertices.count)
        vertices += points
        indices += [n, n+1, n+2, n, n+2, n+3]
    }

    private mutating func panel(_ a: Point, _ b: Point, _ c: Point, _ d: Point,
                                from: SIMD2<Float>, to: SIMD2<Float>) {
        quad([a,b,c,d])
        let span = SIMD2<Float>(Float(Self.width - 1), Float(height - 1))
        let l = from * span + [0.5, 1.5], r = to * span + [0.5, 1.5]
        uv += [l, [l.x, r.y], r, [r.x, l.y]]
    }

    private enum MappedFace: Int { case top = 0, front = 2 }

    private mutating func box(_ p: Point, _ size: Point, _ hex: Int, mapped: MappedFace? = nil) {
        let x = Point(size.x/2, 0, 0), y = Point(0, size.y/2, 0), z = Point(0, 0, size.z/2)
        let a = p-x-y-z, b = p+x-y-z, c = p+x-y+z, d = p-x-y+z
        let e = p-x+y-z, f = p+x+y-z, g = p+x+y+z, h = p-x+y+z
        let tint = Point(Float(hex >> 16), Float((hex >> 8) & 255), Float(hex & 255))
        let base = light.switches.appearance.theme.trim(tint) * light.trim
        let faces: [([Point], Float)] = [
            ([e,h,g,f], 1.12), ([a,b,c,d], 0.42), ([d,c,g,h], 0.91),
            ([b,a,e,f], 0.53), ([a,d,h,e], 0.61), ([c,b,f,g], 0.71)
        ]
        for (i, pair) in faces.enumerated() where i != mapped?.rawValue {
            let (face, shade) = pair
            let index = vertices.count / 4
            write(base * shade, at: index)
            quad(face)
            uv += Array(repeating: [Float(index) + 0.5, 0.5], count: 4)
        }
    }

    @MainActor private func model(_ name: String) throws -> Entity {
        let width = Self.width
        guard let data = CGDataProvider(data: Data(pixels) as CFData),
              let image = CGImage(width: width, height: height + 1, bitsPerComponent: 8, bitsPerPixel: 32,
                                  bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: .init(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                                  provider: data, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
        else { throw CocoaError(.coderInvalidValue) }
        let texture = try TextureResource(image: image, options: .init(semantic: .color, mipmapsMode: .none))
        var material = UnlitMaterial(applyPostProcessToneMap: false)
        material.color = .init(texture: .init(texture))
        var mesh = MeshDescriptor(name: name)
        mesh.positions = .init(vertices)
        mesh.primitives = .triangles(indices)
        mesh.textureCoordinates = .init(uv.map { SIMD2($0.x / Float(width), 1 - $0.y / Float(height + 1)) })
        let model = ModelEntity(mesh: try .generate(from: [mesh]), materials: [material])
        model.name = name
        return model
    }
}
