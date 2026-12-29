import Foundation
import simd

/// A depth map in the plane of a window. Rasterize only on layout or lighting
/// changes. No shadow data depends on the viewer or the display resolution.
struct WindowShadow {
    typealias Point = SIMD3<Float>
    private static let width = 300, height = 180
    private let left: Bool
    let sky: Bool
    private let offset, sill, slope, azimuth: Float
    private var depths: [Float] = []
    private var owners: [Int] = []

    init(_ window: RoomItem, light: Atmosphere, sky: Bool = false) {
        self.sky = sky
        left = window.wall == .left
        offset = window.offset
        sill = window.sill
        let high = light.day * (1 + 1.2 * light.noon)
        slope = sky ? 1.04 + 0.27 * high : 0.40 + 0.21 * high
        let arc = light.direction * 0.32
        azimuth = sky ? 0.26 + 0.13 * light.day - arc * 0.4 : 0.73 + 0.15 * light.day - arc
    }

    /// The two windows use mirrored key lights. A small spread near the top
    /// of the aperture softens the transition into reflected sky light.
    private func project(_ p: Point) -> Point {
        let d = (left ? p.x : p.z) + RoomLayout.halfSize
        let u = (left ? p.z : p.x) + azimuth * d - offset
        let v = (p.y + slope * d - sill) / (1 + (sky ? 0.21 : 0.15) * d)
        return [u / (1 + (sky ? 0.04 : 0.20) * d), v, d]
    }

    private func texel(_ p: Point) -> Point {
        [(p.x + 1.25) * 120, p.y * 120, p.z]
    }

    mutating func cast(_ vertices: [Point], indices: [UInt32], owner: Int) {
        if depths.isEmpty {
            depths = [Float](repeating: 10, count: Self.width * Self.height)
            owners = [Int](repeating: -1, count: depths.count)
        }
        let points = vertices.map { texel(project($0)) }
        for i in stride(from: 0, to: indices.count, by: 3) {
            let a = points[Int(indices[i])]
            let b = points[Int(indices[i+1])]
            let c = points[Int(indices[i+2])]
            let x0 = max(0, Int(floor(min(a.x, b.x, c.x))))
            let x1 = min(Self.width - 1, Int(max(a.x, b.x, c.x)))
            let y0 = max(0, Int(floor(min(a.y, b.y, c.y))))
            let y1 = min(Self.height - 1, Int(max(a.y, b.y, c.y)))
            guard x0 <= x1, y0 <= y1 else { continue }
            let ab = b - a, ac = c - a
            let area = ab.x * ac.y - ab.y * ac.x
            if abs(area) < 0.001 { continue }
            let dx = SIMD2(ac.y, -ab.y) / area
            let dy = SIMD2(-ac.x, ab.x) / area
            for y in y0...y1 {
                var uv = dx * (Float(x0) + 0.5 - a.x) + dy * (Float(y) + 0.5 - a.y)
                for x in x0...x1 {
                    if uv.x >= 0 && uv.y >= 0 && uv.x + uv.y <= 1 {
                        let depth = a.z + uv.x * ab.z + uv.y * ac.z
                        let index = y * Self.width + x
                        if depth < depths[index] {
                            depths[index] = depth
                            owners[index] = owner
                        }
                    }
                    uv += dx
                }
            }
        }
    }

    func transmission(_ point: Point, receiver: Int) -> Float {
        let p = project(point)
        if p.z < 0.001 { return 0 }
        let edge = min(1.25 - abs(p.x), min(p.y, 1.48 - p.y))
        let rail = min(abs(p.x) - 0.059, abs(p.y - 0.99) - 0.040)
        let penumbra = 0.038 + 0.031 * p.z
        let t = min(1, max(0, 0.5 + min(edge, rail) / penumbra))
        let sun = t * t * (3 - 2 * t)
        guard sun > 0, !depths.isEmpty else { return sun }
        let q = texel(p)
        let x = min(Self.width - 3, max(2, Int(q.x)))
        let y = min(Self.height - 3, max(2, Int(q.y)))
        let i = y * Self.width + x
        let radius = p.z > 1.5 ? 2 : 1
        let row = Self.width * radius
        func visible(_ index: Int) -> Float {
            depths[index] > p.z - 0.025 || owners[index] == receiver ? 1 : 0
        }
        let center = 4 * visible(i)
        let edges = visible(i - row) + visible(i + row) + visible(i - radius) + visible(i + radius)
        let corners = visible(i - row - radius) + visible(i - row + radius)
            + visible(i + row - radius) + visible(i + row + radius)
        return sun * (center + 2 * edges + corners) / 16
    }
}
