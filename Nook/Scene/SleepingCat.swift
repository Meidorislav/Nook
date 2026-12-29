import RealityKit
import simd

/// A curled tabby. The fur markings are facets of the coat, so they follow
/// the silhouette and stay readable from either side of the room.
struct SleepingCat {
    private typealias P = SIMD3<Float>
    private var facets: [(points: [P], color: Int, shade: Float)] = []
    private let ginger = 0xFF7909, stripe = 0xD85304, cream = 0xFFEAC1

    @MainActor static func make(daylight: Float) throws -> ModelEntity {
        let model = try mesh(daylight: daylight).model(name: ItemKind.cat.title, children: [])
        model.name = ItemKind.cat.title
        return model
    }

    static func mesh(daylight: Float) -> StudyMesh {
        var cat = SleepingCat()
        cat.body()
        cat.paws()
        cat.head()
        cat.tail()
        return cat.finish(daylight)
    }

    // Sculpt in millimeters, then turn the pose toward the open corner.
    // Normalize once so the footprint and floor contact match the catalog.
    private func finish(_ daylight: Float) -> StudyMesh {
        let turn = simd_quatf(angle: 0.75, axis: [0, 1, 0])
        var low = P(repeating: .infinity), high = -low
        for facet in facets {
            for p in facet.points {
                let v = turn.act(p)
                low = simd_min(low, v)
                high = simd_max(high, v)
            }
        }
        let kind = ItemKind.cat
        let size = P(kind.width, kind.height, kind.depth)
        let scale = size / (high - low)
        let center = P(size.x / 2, 0, size.z / 2)
        let mesh = StudyMesh(daylight: 0.8 + 0.2 * daylight)
        for facet in facets {
            let points = facet.points.map { (turn.act($0) - low) * scale - center }
            mesh.face(points, facet.color, shade: facet.shade)
        }
        return mesh
    }

    private mutating func face(_ points: [P], _ color: Int, _ shade: Float) {
        facets.append((points, color, shade))
    }

    private mutating func body() {
        // Spine sections from tucked shoulder to rump. Each section runs
        // from the belly over the near flank and down the other side.
        let spine: [(x: Float, y: Float, z: Float, depth: Float)] = [
            (-365, 194, -35, 122), (-248, 286, -62, 187), (-92, 344, -96, 235),
            (61, 380, -95, 235), (215, 345, -73, 263), (355, 278, -25, 222), (418, 165, -12, 118)
        ]
        let contour: [(Float, Float)] = [
            (0, 0.70), (0.31, 1), (0.71, 0.87), (0.97, 0.32),
            (1, -0.29), (0.8, -0.85), (0.37, -1), (0, -0.58)
        ]
        let rings = spine.map { s in contour.map { P(s.x, $0.0 * s.y, s.z + $0.1 * s.depth) } }
        let coat: [Float] = [0.50, 0.78, 1.01, 1.13, 1.02, 0.81, 0.55, 0.32]
        face(rings[0], stripe, 0.69)
        face(rings[rings.count - 1], stripe, 0.62)
        for i in 1..<rings.count {
            for j in contour.indices {
                let k = (j + 1) % contour.count
                let a = rings[i - 1][j], b = rings[i][j], c = rings[i][k], d = rings[i - 1][k]
                let shade = coat[j] + (i.isMultiple(of: 2) ? 0.03 : -0.03)
                let color = i == 3 && j < 2 ? stripe : ginger
                if (2...5).contains(i) && (j == 2 || j == 4) {
                    let p = a + (b - a) * 0.37
                    if j == 2 {
                        let q = c + (d - c) * (i == 3 ? 0.53 : 0.35)
                        face([a, p, q, d], color, shade)
                        face([p, c, q], stripe, shade)
                        face([p, b, c], color, shade - 0.02)
                    } else {
                        face([a, p, d], stripe, shade)
                        face([p, b, c], color, shade - 0.08)
                        face([p, c, d], color, shade)
                    }
                } else {
                    face([a, b, c], color, shade - 0.07)
                    face([a, c, d], color, shade + 0.04)
                }
            }
        }
    }

    private mutating func paws() {
        // Cream toes peeking out beneath the face and the folded hind leg.
        for center: P in [[-304, 0, 161], [-140, 0, 137], [82, 0, 128]] {
            let hind = center.x > 0
            let size: P = hind ? [183, 142, 71] : [84, 105, 94]
            let rim: [P] = [
                [-0.95, 0, -1.5], [-1, 0, 0.44], [-0.65, 0, 0.86],
                [0.38, 0, 1], [1, 0, 0.48], [1, 0, -1.5]
            ]
            let base = rim.map { center + size * $0 }
            let top = rim.map { center + size * ($0 * 0.84 + [0, 0.63, -0.02]) }
            let peak = center + size * P(hind ? 0.55 : 0.13, 1, hind ? 0 : -0.32)
            face(base, cream, 0.34)
            for i in rim.indices {
                let j = (i + 1) % rim.count
                let shade: Float = [0.68, 0.99, 0.94, 0.76, 0.59, 0.52][i]
                let color = hind && i >= 2 ? ginger : cream
                if i == 2 && !hind {
                    // Taper the crease between the front toes into the fur.
                    let a = base[i] + (base[j] - base[i]) * 0.48
                    let b = base[i] + (base[j] - base[i]) * 0.57
                    let c = (top[i] + top[j]) / 2
                    face([base[i], a, c, top[i]], cream, shade)
                    face([a, b, c], 0xD29B6E, shade)
                    face([b, base[j], top[j], c], cream, shade + 0.07)
                } else {
                    face([base[i], base[j], top[j], top[i]], color, shade)
                }
                face([peak, top[i], top[j]], color, shade + 0.12)
            }
        }
    }

    private mutating func head() {
        // Mirror the cheek planes, then tilt both sides as one resting head.
        let tilt = simd_quatf(angle: 0.07, axis: [0, 0, 1])
        let yaw = simd_quatf(angle: -0.14, axis: [0, 1, 0])
        for sign: Float in [-1, 1] {
            func point(_ x: Float, _ y: Float, _ z: Float) -> P {
                let p = P(sign * x, y - 170, z)
                return P(-229, 158, 109) + yaw.act(tilt.act(p))
            }
            let crown = point(0, 309, 7), brow = point(0, 244, 140)
            let temple = point(133, 252, 78), cheek = point(166, 155, 74)
            let chin = point(0, 68, 123), jaw = point(113, 84, 86)
            let bridge = point(0, 145, 172), nose = point(0, 114, 185)
            let neck = point(123, 170, -74), nape = point(0, 211, -112)
            let throat = point(0, 70, -34)
            let shade: Float = sign < 0 ? 0.09 : -0.04
            face([crown, temple, neck], ginger, 0.95 + shade)
            face([neck, nape, crown], stripe, 0.82)
            face([neck, cheek, temple], stripe, 0.73 + shade)
            face([neck, jaw, cheek], ginger, 0.64)
            face([neck, throat, jaw], stripe, 0.57)
            face([neck, nape, throat], ginger, 0.6)
            face([jaw, chin, throat], cream, 0.56)
            face([cheek, jaw, chin], cream, 0.81 + shade)
            face([cheek, nose, chin], cream, 0.99 + shade)
            face([cheek, bridge, nose], ginger, 0.88 + shade)
            face([temple, cheek, brow], ginger, 0.94 + shade)
            face([brow, bridge, cheek], ginger, 1.05 + shade)
            let marking = crown + (temple - crown) * 0.35
            face([crown, marking, brow], stripe, 1.05 + shade)
            face([marking, temple, brow], ginger, 1.13 + shade)
            // Closed eyelids lie across the two sloping cheek planes.
            func lid(_ u: Float, _ v: Float) -> P {
                bridge + (cheek - bridge) * u + (brow - bridge) * v + [0, 0, 2]
            }
            let eye = 0x271323
            face([lid(0.17, 0.36), lid(0.32, 0.17), lid(0.45, 0.13), lid(0.42, 0.26)], eye, 1.1)
            face([lid(0.42, 0.26), lid(0.45, 0.13), lid(0.56, 0.15), lid(0.68, 0.23)], eye, 1.1)
            face([point(0, 139, 179), point(21, 137, 170), nose], 0x883222, 1)
            // Folded ear with a narrow golden edge and a darker inner plane.
            let tip = point(174, 366, 45), inner = point(58, 252, 87)
            let outer = point(151, 199, 61), fold = point(112, 225, -44)
            face([tip, inner, fold], ginger, 1.15 + shade)
            face([tip, outer, fold], stripe, 0.82 + shade)
            let inset = tip * 0.75 + inner * 0.15 + outer * 0.1
            face([tip, inner, inset], 0xFFB338, 1.2)
            face([tip, outer, inset], ginger, 1.1 + shade)
            face([inner, outer, inset], 0xAE3423, 0.92 + shade)
        }
    }

    private mutating func tail() {
        let path: [P] = [
            [344, 134, -74], [415, 103, 23], [433, 72, 131], [388, 57, 214], [310, 54, 258],
            [241, 53, 285], [152, 52, 301], [97, 51, 305], [50, 49, 302], [27, 48, 298]
        ]
        var previous: [P] = []
        for i in path.indices {
            let tangent = path[min(i + 1, path.count - 1)] - path[max(i - 1, 0)]
            let across = simd_normalize(P(tangent.z, 0, -tangent.x))
            let radius = i == path.count - 1 ? 29 : min(path[i].y, 66)
            let ring = (0..<8).map { j -> P in
                let a = Float(j) * .pi / 4
                return path[i] + (P(0, cos(a), 0) + across * sin(a)) * radius
            }
            if previous.isEmpty {
                face(ring, stripe, 0.48)
            } else {
                let color = [2, 4, 6].contains(i) ? stripe : ginger
                for j in ring.indices {
                    let k = (j + 1) % ring.count
                    let shade: Float = [1.01, 0.83, 0.66, 0.51, 0.48, 0.56, 0.69, 0.95][j]
                    face([previous[j], previous[k], ring[k], ring[j]], color, shade)
                }
            }
            previous = ring
        }
        face(previous, ginger, 0.87)
    }
}
