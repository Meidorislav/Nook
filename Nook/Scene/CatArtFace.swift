import simd
import Foundation

extension CatArt {
    mutating func face(_ p: CatPose) {
        let yaw = simd_quatf(angle: p.angles.y, axis: [0,1,0])
        let pitch = simd_quatf(angle: -p.angles.x, axis: [1,0,0])
        let roll = simd_quatf(angle: p.angles.z, axis: [0,0,1])
        let rotation = yaw * pitch * roll
        let head = p.head
        for sign: Float in [-1, 1] {
            func point(_ x: Float, _ y: Float, _ z: Float) -> P {
                head + rotation.act(P(sign * x, y, z) * 0.00107)
            }
            let crown = point(0, 130, -8), forehead = point(0, 88, 98)
            let temple = point(119, 88, 59), cheek = point(156, -22, 75)
            let chin = point(0, -104, 85), jaw = point(113, -82, 74)
            let bridge = point(0, -31, 145), nose = point(0, -59, 157)
            let neck = point(117, -5, -81), nape = point(0, 48, -108)
            let throat = point(0, -89, -47)
            let shade: Float = sign < 0 ? 0.055 : -0.035

            tri(crown, temple, neck, .base, 0.89 + shade)
            tri(neck, nape, crown, .stripe, 0.74)
            tri(neck, cheek, temple, .base, 0.64 + shade)
            tri(neck, jaw, cheek, .stripe, 0.64)
            tri(neck, throat, jaw, .stripe, 0.46)
            tri(neck, nape, throat, .base, 0.57)
            tri(jaw, chin, throat, .cream, 0.46)
            tri(cheek, jaw, chin, .cream, 0.68 + shade)
            tri(cheek, nose, chin, .cream, 0.71 + shade)
            tri(cheek, bridge, nose, .cream, 0.72 + shade)
            tri(temple, cheek, forehead, .base, 0.78 + shade)
            tri(forehead, bridge, cheek, .base, 0.78 + shade)
            let marking = crown + (temple - crown) * 0.27
            tri(crown, marking, forehead, .stripe, 0.91 + shade)
            tri(marking, temple, forehead, .base, 0.89 + shade)
            // Triangular forehead and cheek stripes embedded in the face planes.
            func mask(_ x: Float, _ y: Float, _ depth: Float = 1) -> P {
                bridge + (cheek - bridge) * x + (forehead - bridge) * y + rotation.act([0, 0, depth * 0.001])
            }
            tri(mask(0, 0.65), mask(0.11, 0.88), mask(0, 1), .stripe, 0.91)
            tri(mask(0.16, 0.58), mask(0.16, 0.83), mask(0.28, 0.71), .stripe, 0.89)
            tri(mask(0.55, 0.075), mask(0.85, 0.144), mask(0.97, 0.009), .stripe, 0.75)
            tri(cheek, point(168, -34, 39), point(120, -57, 78), .light, 0.66)
            tri(cheek, point(157, -52, 45), point(98, -65, 81), .cream, 0.83)

            // Lowered brow and upper lid meet on the same curved lash line.
            // A narrow residual height keeps the eyes sewn to the skull.
            let open = max(0.035, p.eyelid)
            func eye(_ x: Float, _ y: Float, _ depth: Float = 3) -> P {
                mask(0.39 + 0.217 * x, 0.289 + 0.224 * y * open + (0.057 - 0.042 * open) * x * x, depth)
            }
            let corners: [SIMD2<Float>] = [[-1.11,0],[-0.77,0.82],[0,1.03],[0.74,0.85],[1.08,0.07],
                                           [0.75,-0.75],[0,-1.06],[-0.72,-0.78]]
            for i in corners.indices {
                let a = corners[i], b = corners[(i+1) % corners.count]
                tri(eye(0,0), eye(a.x,a.y), eye(b.x,b.y), .eye, 0.76)
                tri(eye(0,0,4), eye(a.x*0.80,a.y*0.85,4), eye(b.x*0.80,b.y*0.85,4),
                    .iris, i < 4 ? 0.49 : 0.89)
                tri(eye(0,0,5), eye(a.x*0.55,a.y*0.90,5), eye(b.x*0.55,b.y*0.90,5), .eye, 0.75)
            }
            let dot = -0.26 * sign
            quad(eye(dot-0.18,0.42,6),eye(dot,0.69,6),eye(dot+0.18,0.42,6),eye(dot,0.12,6), .white, 1)
            let shut = 1 - open
            let crease = mask(0.39, 0.29, 7)
            let thickness = rotation.act(P(0, 0.0007 + 0.0053 * shut, 0))
            tri(eye(-1.06,0.03,7), crease - thickness, crease + thickness, .ink, 0.67)
            tri(eye(1.09,0.05,7), crease - thickness, crease + thickness, .ink, 0.67)

            let muzzle = point(34, -54, 152)
            let edge = point(86, -54, 119)
            let lip = point(0, -72, 148)
            tri(muzzle, bridge, edge, .cream, 0.68)
            tri(muzzle, edge, point(33, -83, 133), .cream, 0.72)
            tri(muzzle, point(33, -83, 133), lip, .cream, 0.68)
            tri(muzzle, nose, lip, .cream, 0.85)
            tri(muzzle, bridge, nose, .cream, 0.91)
            tri(point(0, -38, 158), point(20, -40, 155), nose, .nose, 0.86)
            tri(point(0, -38, 158), point(20, -40, 155), point(0, -32, 148), .inner, 0.91)
            tri(nose, point(2, -69, 150), point(0, -69, 150), .ink, 0.76)
            ribbon(point(0, -67, 151), point(16, -74, 147), point(34, -69, 147), 0.0026, .ink, 0.61)
            let tongue = 1 + 29 * p.lick
            tri(point(0, -70, 145), point(13, -71, 144), point(0, -71 - tongue, 144 + tongue), .tongue, 0.89)
            for i in 0..<3 {
                let f = Float(i) - 1
                let base = point(55, -53 + f * 7, 141)
                let end = point(197 - f * 6, -51 + f * 28, 109)
                let center = point(109, -50 + f * 17, 134)
                ribbon(base, center, end, 0.0018, .whisker, 0.92)
                tri(base, point(51, -55 + f * 7, 143), point(54, -56 + f * 7, 144), .seam, 0.68)
            }

            // Ear pivot sits just inside the temple, with a recessed inner fold.
            let pivot = point(96, 68, 32)
            let angle = p.ear * (sign < 0 ? 0.17 : -0.31)
            let flick = simd_quatf(angle: angle, axis: rotation.act([0,0,1]))
            let tip = pivot + flick.act(point(147, 177, 24) - pivot)
            let inner = point(39, 93, 82), outer = point(145, 19, 47)
            let fold = point(104, 71, -50)
            tri(tip, inner, fold, .base, 0.91 + shade)
            tri(tip, outer, fold, .stripe, 0.74 + shade)
            tri(outer, inner, fold, .base, 0.75)
            let inset = tip * 0.76 + inner * 0.115 + outer * 0.125
            let a = inner * 0.72 + tip * 0.11 + outer * 0.17
            let b = outer * 0.73 + tip * 0.11 + inner * 0.16
            quad(tip, inner, a, inset, .light, 0.99)
            quad(tip, outer, b, inset, .base, 0.93 + shade)
            quad(a, inner, outer, b, .base, 0.79)
            let center = (a + b + inset) / 3 - rotation.act([0,0,0.008])
            tri(a, inset, center, .inner, 0.79)
            tri(b, inset, center, .inner, 0.61)
            tri(a, b, center, .fold, 0.66)
        }
    }
}
