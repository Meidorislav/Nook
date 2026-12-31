import Foundation
import simd

extension Study {
    static func monitor(_ m: StudyMesh, display: RoomSwitches.Display) {
        m.box([0, 0.011, 0], [0.32, 0.022, 0.18], 0x242237)
        m.box([0, 0.023, 0], [0.30, 0.004, 0.16], 0x44475A)
        m.box([0, 0.151, -0.049], [0.068, 0.26, 0.045], 0x202136)
        m.box([0, 0.343, -0.051], [0.19, 0.15, 0.066], 0x373951)
        m.box([0, 0.375, -0.018], [0.94, 0.53, 0.045], 0x141627)
        if display != .code {
            m.emissive = true
            if display == .sunset {
                landscape(m)
            } else if display == .browser {
                browser(m)
            } else {
                m.box([0, 0.38, 0.006], [0.90, 0.48, 0.002], 0x0C0D1C)
                m.face([[-0.45, 0.14, 0.008], [-0.31, 0.14, 0.008],
                        [0.05, 0.62, 0.008], [-0.45, 0.62, 0.008]], 0x121426)
            }
            m.box([0.433, 0.124, 0.006], [0.017, 0.005, 0.002], display == .sleep ? 0xE47838 : 0x9DEBFC)
            return
        }
        m.box([0, 0.38, 0.006], [0.90, 0.48, 0.002], 0x202337)
        m.box([-0.37, 0.38, 0.008], [0.16, 0.48, 0.002], 0x38354B)
        // Short syntax fragments on the display. They never use system or user content.
        m.emissive = true
        m.box([0.433, 0.124, 0.006], [0.017, 0.005, 0.002], 0x9DEBFC)
        let accents = [0xE66D7B, 0x4DC2BA, 0xF5A546, 0x9785D2]
        // The last two rows belong to the moving insertion point.
        for row in 0..<8 {
            let y = 0.575 - Float(row) * 0.042
            let x = -0.24 + Float([0, 1, 2, 1, 2][row % 5]) * 0.035
            let width = Float((row * 3) % 5 + 2) * 0.035
            m.box([x + width/2, y, 0.010], [width, 0.013, 0.002], accents[row % 4])
            let tail = Float((row * 4) % 7 + 1) * 0.035
            m.box([x + width + tail/2 + 0.019, y, 0.010], [tail, 0.013, 0.002], accents[(row+1) % 4])
            if row < 6 {
                m.box([-0.39, y, 0.011], [0.065, 0.012, 0.002], 0xFFB36C)
            }
        }
    }

    /// A fictitious reading page drawn entirely from local geometry.
    private static func browser(_ m: StudyMesh) {
        func point(_ x: Float, _ y: Float, _ layer: Float) -> Point {
            [(x - 45) * 0.01, 0.14 + y * 0.01, 0.006 + layer * 0.0007]
        }
        func band(_ x: Float, _ y: Float, _ w: Float, _ h: Float, _ layer: Float, _ color: Int) {
            m.face([point(x, y, layer), point(x + w, y, layer),
                    point(x + w, y + h, layer), point(x, y + h, layer)], color)
        }
        band(0, 0, 90, 48, 0, 0xDDE3DD)
        band(0, 42, 90, 6, 1, 0x41456D)
        for (i, tint) in [0xFD725B, 0xFFE366, 0x65DAAF].enumerated() {
            m.disc(point(Float(i * 4 + 3), 45, 2), 0.012, 0.012, tint, front: true)
        }
        band(18, 43.5, 58, 3, 2, 0xB6C7CD)
        band(82, 44, 5, 2, 2, 0xFAE0AB)

        // A seaside postcard with a distant island and a striped sail.
        band(4, 17, 47, 22, 1, 0x61C5DC)
        m.disc(point(17, 30, 2), 0.059, 0.059, 0xFFE46A, front: true)
        m.face([point(4, 24, 3), point(31, 24, 3), point(12, 31, 3), point(4, 28, 3)], 0x397A84)
        band(4, 17, 47, 7, 4, 0x305385)
        band(11, 21, 12, 1.4, 5, 0xF5A258)
        band(13, 19, 9, 1, 5, 0xFBD68C)
        band(30, 21, 16, 2, 5, 0x263953)
        m.face([point(30, 24, 5), point(38, 24, 5), point(38, 37, 5)], 0xFFF9D1)
        m.face([point(39, 24, 5), point(45, 24, 5), point(39, 34, 5)], 0xEF6853)
        band(56, 35, 29, 4, 1, 0x283E6C)
        for row in 0..<4 {
            band(56, Float(30 - row * 4), row == 3 ? 17 : 28, 1.7, 1, 0x7292A4)
        }
        for i in 0..<3 {
            let x = Float(i * 28 + 4)
            band(x, 4, 9, 9, 1, [0xF3815C, 0xFEBA47, 0x279E9F][i])
            band(x + 11, 10, 13, 2, 1, 0x34446B)
            band(x + 11, 6, 9, 1.5, 1, 0x7893A5)
        }
    }

    /// Layered paper silhouettes on a 90 × 48 grid. Small depth offsets keep
    /// the setting sun behind the ridges at every viewing angle.
    private static func landscape(_ m: StudyMesh) {
        func point(_ x: Float, _ y: Float, _ layer: Float) -> Point {
            [(x - 45) * 0.01, 0.14 + y * 0.01, 0.006 + layer * 0.0006]
        }
        func band(_ x: Float, _ y: Float, _ w: Float, _ h: Float, _ layer: Float, _ color: Int) {
            m.face([point(x, y, layer), point(x + w, y, layer),
                    point(x + w, y + h, layer), point(x, y + h, layer)], color)
        }
        let sky = [0xFFA449, 0xFF8847, 0xFA7058, 0xF35D6A, 0xD9507C, 0xB44F8D, 0x884A9B, 0x604595]
        for (row, color) in sky.enumerated() {
            band(0, 16 + Float(row * 4), 90, 4, 0, color)
        }
        m.disc(point(56, 27, 1), 0.095, 0.095, 0xFFE880, front: true)
        band(6, 40, 15, 1, 2, 0xFC9A95)
        band(14, 38, 17, 1, 2, 0xFC9A95)
        band(60, 30, 18, 1, 2, 0xFFBD70)
        band(69, 32, 15, 1, 2, 0xFFBD70)

        func ridge(_ heights: [Float], _ layer: Float, _ color: Int) {
            let step = 90 / Float(heights.count - 1)
            for i in 1..<heights.count {
                let x = Float(i) * step
                m.face([point(x - step, 16, layer), point(x, 16, layer),
                        point(x, heights[i], layer), point(x - step, heights[i-1], layer)], color)
            }
        }
        ridge([25, 30, 34, 29, 33, 24, 21, 20, 26, 31, 26], 3, 0x9E487E)
        ridge([35, 29, 24, 26, 22, 18, 17, 20, 19, 25, 29], 4, 0x513771)
        band(0, 0, 90, 16, 0, 0x573F91)
        band(0, 7, 90, 9, 1, 0x9D508B)
        band(0, 12, 90, 4, 2, 0xEA696C)
        for row in 0..<7 {
            let w = 17 - Float(row * 2)
            band(56 - w/2 + (row.isMultiple(of: 2) ? -1 : 1), 15 - Float(2 * row), w, 1, 3, 0xFFD572)
        }
        let ink = 0x241F4B
        m.face([point(0, 0, 5), point(48, 0, 5), point(0, 15, 5)], ink)
        m.face([point(61, 0, 5), point(90, 0, 5), point(90, 9, 5)], ink)
        for x: Float in [6, 13, 19, 29, 75, 84] {
            let h: Float = x == 13 ? 27 : x == 29 || x == 75 ? 9 : 18
            let y: Float = (x > 60 ? x - 61 : 48 - x) * 0.29
            band(x - 0.5, y - 1, 1, h * 0.55, 6, ink)
            for tier: Float in [0, 1, 2] {
                let dy = y + (0.18 + tier * 0.19) * h
                let half = h * (0.19 - tier * 0.03)
                m.face([point(x - half, dy, 7), point(x + half, dy, 7),
                        point(x, dy + h * 0.44, 7)], ink)
            }
        }
    }

    static func tower(_ m: StudyMesh) {
        let graphite = 0x272538
        for x: Float in [-0.11, 0.11] {
            for z: Float in [-0.21, 0.21] {
                m.box([x, 0.011, z], [0.068, 0.022, 0.062], graphite)
            }
        }
        m.box([0, 0.31, -0.011], [0.31, 0.579, 0.532], graphite)
        m.box([0, 0.31, 0.257], [0.298, 0.568, 0.012], 0x171C30)
        m.box([-0.156, 0.31, -0.02], [0.003, 0.506, 0.442], 0x213449)
        for y: Float in [0.245, 0.27] {
            m.box([-0.158, y, -0.056], [0.002, 0.021, 0.292], 0x41607C)
        }
        // Light reflected in the side panel, the top intake and two USB ports.
        m.face([[-0.159, 0.543, -0.215], [-0.159, 0.543, -0.12],
                [-0.159, 0.305, 0.062], [-0.159, 0.305, 0.022]], 0x3E6580)
        for i in 0..<7 {
            m.box([0, 0.599, -0.19 + Float(i)*0.043], [0.219, 0.002, 0.019], 0x111526)
        }
        for x: Float in [-0.10, -0.055] {
            m.box([x, 0.574, 0.265], [0.028, 0.012, 0.005], 0x536689)
        }
        m.emissive = true
        m.disc([0.105, 0.574, 0.266], 0.009, 0.009, 0x54ECE1, front: true)
        m.box([-0.159, 0.259, -0.054], [0.002, 0.006, 0.24], 0x35B0BF)
        let fanHeights: [Float] = [0.165, 0.418]
        for y in fanHeights {
            let center = Point(0, y, 0.263)
            for (index, band) in [(0.121, 0x254058), (0.111, 0x1C738B), (0.102, 0x207E91),
                                  (0.089, 0x1B9EA6), (0.081, 0x123549)].enumerated() {
                let r = Float(band.0)
                m.disc(center + [0, 0, Float(index + 1)*0.002], r, r, band.1, front: true)
            }
            m.disc(center + [0, 0, 0.014], 0.024, 0.024, 0x30657C, front: true)
            m.disc(center + [0, 0, 0.016], 0.016, 0.016, 0x193244, front: true)
        }
        for y in fanHeights {
            let center = Point(0, y, 0.275)
            func point(_ angle: Float, _ radius: Float) -> Point {
                center + [cos(angle) * radius, sin(angle) * radius, 0]
            }
            m.startPart(.rotor, at: center)
            for i in 0..<7 {
                let a = Float(i) * 2 * .pi / 7
                let edge = point(a + 0.33, 0.075)
                let tip = point(a + 0.72, 0.078)
                m.face([point(a, 0.018), edge, tip, point(a + 0.64, 0.020)], 0x306C80)
                m.face([edge, point(a + 0.56, 0.079), tip], 0x68BDC6)
            }
            m.startPart(.ring, at: center)
            for i in 0..<20 {
                let a = Float(i) * .pi / 10
                let b = Float(i + 1) * .pi / 10
                m.face([point(a, 0.089), point(a, 0.102), point(b, 0.102), point(b, 0.089)], 0x52FFF5)
            }
        }
    }

    static func keyboard(_ m: StudyMesh) {
        m.box([0, 0.009, 0], [0.46, 0.018, 0.16], 0x26263B)
        m.box([0, 0.018, 0], [0.449, 0.005, 0.15], 0x161926)
        for row in 0..<4 {
            for column in 0..<12 {
                if row == 3 && (4...7).contains(column) { continue }
                let space = row == 3 && column == 3
                let x = -0.198 + Float(column) * 0.036 + (space ? 0.072 : 0)
                let z = -0.052 + Float(row) * 0.035
                let accent = (row == 0 && column == 0) || (row >= 2 && column >= 10)
                let width: Float = space ? 0.088 : 0.016
                let rgb = accent ? 0xFF8A28 : (row == 3 ? 0x727385 : 0x9799AC)
                func cap(_ w: Float, _ d: Float, _ y: Float) -> [Point] {
                    [[x-w,y,z-d], [x-w,y,z+d], [x+w,y,z+d], [x+w,y,z-d]]
                }
                let lower = cap(width, 0.015, 0.020)
                let upper = cap(width - 0.003, 0.012, 0.038)
                for i in lower.indices {
                    let j = (i + 1) % 4
                    m.face([lower[i], lower[j], upper[j], upper[i]], rgb, shade: 0.46 + Float(i) * 0.1)
                }
                m.face(upper, rgb, shade: 1.05)
            }
        }
    }

    static func mouse(_ m: StudyMesh) {
        // Faceted palm arch, two separate click plates and a recessed wheel.
        let profile: [(z: Float, w: Float, h: Float)] = [
            (-0.07, 0.030, 0.02), (-0.055, 0.045, 0.033), (-0.008, 0.044, 0.048),
            (0.025, 0.05, 0.055), (0.059, 0.042, 0.036), (0.07, 0.025, 0.021)
        ]
        for sign: Float in [-1, 1] {
            let sections = profile.map { (z,w,h) -> [Point] in
                let gap: Float = z < 0 ? 0.0025 : 0
                return [[sign*gap, h, z], [sign*w*0.68, h*0.91, z], [sign*w,h*0.51,z],
                        [sign*w*0.92,0,z], [0,0,z]]
            }
            for i in 1..<sections.count {
                let a = sections[i-1], b = sections[i]
                for j in 0..<4 {
                    m.face([a[j], a[j+1], b[j+1], b[j]], 0x515167, shade: 1.08 - Float(j)*0.26)
                }
            }
            m.face(sections[0], 0x313049)
            m.face(sections[sections.count-1], 0x343448)
        }
        m.box([0, 0.016, -0.035], [0.01, 0.03, 0.06], 0x1B1A28)
        m.box([0, 0.043, -0.032], [0.01, 0.014, 0.025], 0x151522)
    }

    static func mug(_ m: StudyMesh) {
        let red = 0xFB3412
        let base = Point(-0.032, 0, 0)
        // The rim and recessed coffee stay legible even when the mug is
        // rotated away from the viewer. Keep the warm glaze in shadow.
        func vertex(_ i: Int, _ radius: Float, _ y: Float) -> Point {
            let angle = Float(i) * .pi / 6
            return base + Point(radius * cos(angle), y, radius * sin(angle))
        }
        for i in 0..<12 {
            let j = i + 1
            let a = vertex(i, 0.066, 0.155), b = vertex(j, 0.066, 0.155)
            let c = vertex(i, 0.056, 0.155), d = vertex(j, 0.056, 0.155)
            let value = 0.92 + 0.19 * cos(Float(i) * .pi / 6 + 0.45)
            m.face([vertex(i, 0.055, 0), vertex(j, 0.055, 0), b, a], red, shade: value)
            m.face([a, b, d, c], 0xFFBD55, shade: 1.14)
            m.face([c, d, vertex(j, 0.056, 0.136), vertex(i, 0.056, 0.136)], 0x912820, shade: 1.04)
        }
        m.disc(base + [0, 0.139, 0], 0.056, 0.056, 0x411727)
        m.disc(base + [0.022, 0.14, -0.02], 0.019, 0.006, 0xAC5730)
        let handle: [Point] = [
            [0.021, 0.12, 0], [0.069, 0.12, 0], [0.087, 0.103, 0],
            [0.085, 0.064, 0], [0.067, 0.041, 0], [0.02, 0.04, 0]
        ]
        for i in 1..<handle.count {
            m.beam(handle[i-1], handle[i], 0.021, 0xFF5029)
        }
    }

    static func deskLamp(_ m: StudyMesh, lit: Bool) {
        let metal = 0x343448
        m.box([-0.10, 0.015, 0], [0.14, 0.03, 0.16], metal)
        m.box([-0.10, 0.032, 0], [0.126, 0.006, 0.147], 0x515060)
        m.beam([-0.11, 0.03, 0], [-0.101, 0.28, -0.035], 0.034, metal)
        m.beam([-0.101, 0.28, -0.035], [-0.12, 0.548, 0], 0.031, metal)
        m.beam([-0.12, 0.548, 0], [-0.052, 0.58, 0], 0.026, metal)
        for hinge: Point in [[-0.101, 0.28, -0.035], [-0.12, 0.548, 0]] {
            m.wheel(hinge, radius: 0.023, depth: 0.044, rgb: 0x242534)
            m.disc(hinge + [0,0,0.023], 0.012, 0.012, 0xBD8F62, front: true)
        }
        m.box([0.05, 0.58, 0], [0.24, 0.04, 0.08], metal)
        m.emissive = lit
        m.box([0.05, 0.55, 0], [0.224, 0.020, 0.078], lit ? 0xFFB53C : 0x545365)
        m.box([0.05, 0.55, 0.04], [0.212, 0.012, 0.004], lit ? 0xFFF9BD : 0xBAB6B1)
        m.box([0.05, 0.538, 0], [0.212, 0.004, 0.072], lit ? 0xFFF9BD : 0xBAB6B1)
    }
}
