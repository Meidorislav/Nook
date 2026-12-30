import CoreGraphics
import Foundation
import RealityKit
import simd

/// Each item owns a mesh in meters, with optional moving children. Its origin
/// is the center of the footprint at floor level, with the front facing local +Z.
@MainActor
enum Study {
    typealias Point = SIMD3<Float>

    static func make(_ kind: ItemKind, daylight: Float, children: [RoomItem] = []) throws -> Entity {
        let mesh = try geometry(kind, daylight: daylight)
        let model = try mesh.model(name: kind.title, children: children)
        model.scale = .init(repeating: kind.scale)
        model.name = kind.title
        return model
    }

    static func geometry(_ kind: ItemKind, daylight: Float, variant: Int = 0) throws -> StudyMesh {
        let mesh = StudyMesh(daylight: daylight)
        switch kind {
        case .desk: desk(mesh)
        case .monitor: monitor(mesh, display: RoomSwitches.Display(rawValue: variant) ?? .code)
        case .tower: tower(mesh)
        case .turntable: Turntable.build(mesh)
        case .deskLamp: deskLamp(mesh, lit: variant == 0)
        case .keyboard: keyboard(mesh)
        case .mouse: mouse(mesh)
        case .mug: mug(mesh)
        case .deskMat: mesh.box([0, 0.004, 0], [0.81, 0.008, 0.29], 0x383859, surface: .deskMat)
        case .chair: chair(mesh)
        case .plant: plant(mesh)
        case .bed: bed(mesh)
        case .mattress: mattress(mesh)
        case .pillow: pillow(mesh)
        case .duvet: duvet(mesh)
        case .nightstand: nightstand(mesh)
        case .bedsideLamp: bedsideLamp(mesh, lit: variant == 0)
        case .rug: rug(mesh)
        default: throw CocoaError(.coderInvalidValue)
        }
        return mesh
    }

    private static func desk(_ m: StudyMesh) {
        let steel = 0x63627B
        for x: Float in [-0.76, 0.76] {
            m.beam([x, 0.0051, -0.34], [x, 0.70, -0.23], 0.065, steel)
            m.beam([x, 0.0051, 0.34], [x, 0.70, 0.23], 0.065, steel)
            m.box([x, 0.13, 0], [0.05, 0.045, 0.61], steel)
        }
        m.box([0, 0.64, -0.225], [1.54, 0.055, 0.055], 0x303451)
        m.box([0, 0.73, 0], [1.72, 0.08, 0.749], 0xED7E1D, surface: .desk)
        m.box([0, 0.765, 0.3745], [1.71, 0.008, 0.001], 0xFFD87C)
        m.box([0, 0.694, 0.373], [1.71, 0.006, 0.004], 0x873222)
        for side: Float in [-1, 1] {
            m.box([side * 0.76, 0.015, 0.338], [0.072, 0.03, 0.072], 0x37334B)
            m.box([side * 0.76, 0.015, -0.338], [0.072, 0.03, 0.072], 0x37334B)
            m.box([side * 0.76, 0.649, 0], [0.084, 0.08, 0.55], 0x50495B)
            m.disc([side * 0.76, 0.646, 0.277], 0.017, 0.017, 0xDF9252, front: true)
        }
    }

    private static func chair(_ m: StudyMesh) {
        let base: Point = [0, 0.09, 0]
        for i in 0..<5 {
            let a = Float(i) * 2 * .pi / 5
            let foot = base + Point(0.276 * cos(a), -0.015, 0.276 * sin(a))
            m.beam(base, foot, 0.045, 0x35394B)
            m.box(foot - [0, 0.024, 0], [0.041, 0.04, 0.041], 0x202236)
            let hub = foot - Point(0, 0.041, 0)
            for sign: Float in [-1, 1] {
                m.wheel(hub + [0, 0, sign * 0.016], radius: 0.034, depth: 0.023, rgb: 0x222033)
                m.disc(hub + [0, 0, sign * 0.028], 0.014, 0.014, 0x747080, front: true)
            }
        }
        m.pot([0, 0.068, 0], 0.059, 0.057, 0.086, 0x242430)
        m.pot([0, 0.154, 0], 0.042, 0.042, 0.132, 0x454764)
        m.pot([0, 0.286, 0], 0.032, 0.032, 0.14, 0xAAA9B4)
        m.beam([0.14, 0.43, 0.06], [0.258, 0.399, 0.08], 0.016, 0x48415C)
        m.box([0.266, 0.398, 0.08], [0.062, 0.027, 0.044], 0x272336)
        m.box([0, 0.45, 0], [0.49, 0.047, 0.435], 0x313553)
        m.cushion(center: [0, 0.505, 0], width: 0.54, depth: 0.49, back: false)
        m.beam([0, 0.46, -0.185], [0, 0.65, -0.211], 0.068, 0x373F65)
        m.cushion(center: [0, 0.83, -0.238], width: 0.46, depth: 0.42, back: true)
    }

    private static func plant(_ m: StudyMesh) {
        m.pot(.zero, 0.115, 0.123, 0.025, 0x7E2925)
        m.pot([0, 0.025, 0], 0.142, 0.195, 0.39, 0xEE4320)
        m.pot([0, 0.37, 0], 0.19, 0.19, 0.018, 0x91382D)
        m.pot([0, 0.39, 0], 0.201, 0.21, 0.05, 0xFF5729)
        m.disc([0, 0.441, 0], 0.178, 0.178, 0x883428)
        m.disc([0, 0.443, 0], 0.157, 0.157, 0x432628)
        for i in 0..<7 {
            let a = Float(i) * 2.4
            let r = i.isMultiple(of: 2) ? Float(0.125) : 0.081
            m.pot([r * cos(a), 0.444, r * sin(a)], 0.018, 0.012, 0.009, 0x925034)
        }
        m.startPart(.leaves, at: [0, 0.443, 0])
        // Narrow stems split at the soil line before the leaves unfold.
        for side: Float in [-1, 1] {
            m.beam([side * 0.043, 0.444, 0], [side * 0.095, 0.756, -0.02], 0.026, 0x688417)
        }
        // A central spear and four outward-folding leaves. The ridge runs
        // down the leaf instead of meeting all tips in a flat radial fan.
        let leaves: [(bend: Point, tip: Point, side: Point)] = [
            ([-0.13, 0.94, 0.06], [-0.26, 1.17, 0.23], [0.09, 0.05, -0.07]),
            ([-0.07, 1.10, 0.03], [0.02, 1.43, -0.05], [0.12, -0.04, -0.103]),
            ([0.114, 0.97, -0.09], [0.26, 1.24, -0.26], [0.086, -0.041, -0.085]),
            ([-0.146, 0.86, 0.127], [-0.26, 0.645, 0.26], [0.094, 0.087, -0.039]),
            ([0.143, 0.816, -0.115], [0.26, 0.619, -0.259], [0.069, -0.077, -0.095])
        ]
        for (i, leaf) in leaves.enumerated() {
            let base: Point = [0, 0.42, 0]
            let mid = leaf.bend, tip = leaf.tip, side = leaf.side
            let ridge = mid + (i < 3 ? [0.035, 0.03, 0.05] : [0.04, 0.07, 0.05])
            let pair = [(0x668010, 0xC4DA0E), (0x618814, 0xB7D710), (0x84A50C, 0xC7DD1A)][i % 3]
            m.face([base, mid + side, ridge], pair.0, shade: 0.50)
            m.face([mid + side, tip, ridge], pair.0, shade: 0.80)
            m.face([base, ridge, mid - side], pair.1, shade: 0.64)
            m.face([ridge, tip, mid - side], pair.1, shade: 1)
        }
    }

    private static func bed(_ m: StudyMesh) {
        for x: Float in [-0.51, 0.51] {
            for z: Float in [-0.85, 0.85] {
                m.box([x, 0.11, z], [0.084, 0.22, 0.084], 0xEA762C)
            }
        }
        m.box([0, 0.27, 0], [1.18, 0.12, 1.9], 0xF98B34)
        m.box([0, 0.252, 0.949], [1.12, 0.022, 0.006], 0x9F4329)
        for side: Float in [-1, 1] {
            m.box([side * 0.584, 0.315, 0], [0.013, 0.019, 1.89], 0xFFAB54)
            m.disc([side * 0.51, 0.28, 0.954], 0.014, 0.014, 0xF5BD76, front: true)
        }
    }

    private static func mattress(_ m: StudyMesh) {
        m.box([0, 0.10, 0], [1.146, 0.20, 1.874], 0xFFDEB6, surface: .mattress)
        m.box([0, 0.025, 0.938], [1.149, 0.012, 0.004], 0xE9A674)
        for side: Float in [-1, 1] {
            m.box([side * 0.573, 0.025, 0], [0.003, 0.012, 1.88], 0xE9A674)
        }
    }

    private static func pillow(_ m: StudyMesh) {
        // The pillow swells up from a pinched seam, with uneven ends.
        let seam: [Point] = [
            [-0.43, 0.65, -0.87], [-0.12, 0.61, -0.93], [0.37, 0.65, -0.89],
            [0.45, 0.59, -0.64], [0.41, 0.65, -0.42], [-0.13, 0.60, -0.40],
            [-0.40, 0.64, -0.45], [-0.46, 0.61, -0.62]
        ].map { $0 + Point(0, -0.53, 0.67) }
        let fold = seam.map { $0 * [0.985, 1, 0.97] - [0, 0.014, 0] }
        let top = seam.map { $0 * [0.66, 0.4, 0.58] + [0, 0.18, 0] }
        let base = seam.map { $0 * [0.81, 0, 0.78] }
        m.face(base, 0xC19B8D)
        for i in seam.indices {
            let j = (i + 1) % seam.count
            m.face([base[i], base[j], fold[j], fold[i]], 0xFEB988, shade: i == 3 ? 0.57 : 0.47)
            m.face([fold[i], fold[j], seam[j], seam[i]], 0xFFC288, shade: 0.85)
            m.face([seam[i], seam[j], top[j], top[i]], 0xFFE1AA, shade: [0.78, 0.90, 0.70, 0.60, 0.66, 0.89, 1, 0.98][i])
            m.face([top[i], top[j], [0, 0.25, -0.01]], 0xFFF3CB, shade: i.isMultiple(of: 2) ? 0.93 : 0.84)
        }
    }

    private static func duvet(_ m: StudyMesh) {
        // Each section runs from one hanging hem to the other. The last two
        // sections roll over the footboard, keeping a loose, uneven edge.
        let x: [Float] = [-0.66, -0.59, -0.43, -0.16, 0.19, 0.45, 0.59, 0.66]
        let z: [Float] = [-0.30, -0.14, 0.16, 0.48, 0.77, 0.96, 1.02]
        let height: [[Float]] = [
            [0.34, 0.57, 0.63, 0.65, 0.62, 0.64, 0.56, 0.37],
            [0.31, 0.58, 0.685, 0.67, 0.68, 0.62, 0.58, 0.33],
            [0.29, 0.56, 0.60, 0.63, 0.58, 0.64, 0.57, 0.23],
            [0.33, 0.55, 0.62, 0.70, 0.62, 0.59, 0.55, 0.30],
            [0.24, 0.57, 0.60, 0.59, 0.68, 0.61, 0.58, 0.33],
            [0.20, 0.56, 0.57, 0.56, 0.59, 0.58, 0.56, 0.28],
            [0.17, 0.29, 0.34, 0.30, 0.35, 0.32, 0.27, 0.21]
        ]
        func point(_ i: Int, _ j: Int) -> Point {
            let skew: Float = j == 0 ? x[i] * 0.09 : 0
            return [x[i], height[j][i] - 0.53, z[j] + skew - 0.33]
        }
        func facet(_ a: Point, _ b: Point, _ c: Point) {
            let n = simd_normalize(simd_cross(c - a, b - a))
            let light = simd_dot(n, simd_normalize(Point(-0.74, 0.86, 0.39)))
            m.face([a, c, b], 0x18CDB8, shade: 0.155 + light * 0.97)
        }
        func hem(_ a: Point, _ b: Point) {
            let drop: Point = [0, 0.023, 0]
            let seam: Point = [0, 0.006, 0]
            m.face([a, b, b - seam, a - seam], 0x2FCCB0, shade: 0.94)
            m.face([a - seam, b - seam, b - drop, a - drop], 0x125B62)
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
                if j == 1 {
                    hem(a, b)
                    let foldA = a + (d - a) * 0.36 + [0, 0.007, 0]
                    let foldB = b + (c - b) * 0.36 + [0, 0.007, 0]
                    m.face([a, b, foldB, foldA], 0x4DE0C5, shade: 1.01)
                    hem(foldA, foldB)
                }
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
        m.box([0, 0.34, 0.228], [0.438, 0.39, 0.016], 0xFE891F)
        m.box([0, 0.365, 0.237], [0.438, 0.012, 0.004], 0x853323)
        m.box([0, 0.36, 0.239], [0.433, 0.004, 0.002], 0xFFAF45)
        m.box([0, 0.46, 0.24], [0.144, 0.04, 0.008], 0x834935)
        m.box([0, 0.465, 0.246], [0.13, 0.026, 0.008], 0xF1BB67)
        m.box([0, 0.58, 0], [0.50, 0.06, 0.50], 0xFFAB42, surface: .nightstand)
    }

    private static func bedsideLamp(_ m: StudyMesh, lit: Bool) {
        m.box([0, 0.022, 0], [0.174, 0.044, 0.16], 0x443347)
        m.pot([0, 0.044, 0], 0.048, 0.029, 0.025, 0xB46B37)
        m.pot([0, 0.068, 0], 0.024, 0.024, 0.206, 0x4D3841)
        let bottom: [Point] = [
            [-0.143, 0.23, -0.143], [0.143, 0.23, -0.143],
            [0.143, 0.23, 0.143], [-0.143, 0.23, 0.143]
        ]
        let center: Point = [0, 0.449, 0]
        let top = bottom.map { center + ($0 - center) * [0.45, 0, 0.45] }
        m.emissive = lit
        let linen = lit ? [0xFFA629, 0xFFAD2E, 0xFFF990, 0xFFDA43] : [0xAD8373, 0xBA916F, 0xE7BE96, 0xC99A78]
        for i in bottom.indices {
            let j = (i + 1) % bottom.count
            m.face([bottom[i], bottom[j], top[j], top[i]], linen[i])
            m.face([bottom[i], bottom[j], bottom[j] + [0, -0.009, 0], bottom[i] + [0, -0.009, 0]], lit ? 0xFFD259 : 0xA67A59)
        }
        m.face(top, lit ? 0xFFFED1 : 0xE8C597)
        m.face(top.map { center + ($0 - center) * 0.68 + [0, 0.001, 0] }, lit ? 0xFFC536 : 0x513846)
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
