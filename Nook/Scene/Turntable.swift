import Foundation
import RealityKit
import simd

/// A silent belt-drive deck. The record and arm are local joints, so their
/// pivots move with the plinth when the owner is rotated or reparented.
@MainActor
final class Turntable {
    private typealias P = SIMD3<Float>
    private let record: Entity
    private let arm: Entity
    private let playing: Bool
    private var angle: Float
    private var cue: Float
    private var last: TimeInterval?

    init?(object: Entity, playing: Bool, previous: Turntable?) {
        guard let record = object.findEntity(named: StudyMesh.Joint.record.rawValue),
              let arm = object.findEntity(named: StudyMesh.Joint.tonearm.rawValue) else { return nil }
        self.record = record
        self.arm = arm
        self.playing = playing
        object.findEntity(named: StudyMesh.Joint.indicator.rawValue)?.isEnabled = playing
        // Carry only the pose into the replacement graph, never old entities.
        angle = previous?.angle ?? 0
        cue = previous?.cue ?? (playing ? 1 : 0)
    }

    func animate(at time: TimeInterval) {
        // The layout builder initializes all joints at time zero. Ignore that
        // synthetic frame when the first real timestamp arrives.
        let dt = Float(min(0.1, max(0, time - (last ?? time))))
        if time > 0 { last = time }
        if playing {
            // One revolution in 1.8 s at 33 1/3 RPM, clockwise from above.
            angle = (angle - dt * (2 * .pi / 1.8)).truncatingRemainder(dividingBy: 2 * .pi)
        }
        record.orientation = simd_quatf(angle: angle, axis: [0, 1, 0])
        cue = min(1, max(0, cue + (playing ? dt : -dt) * 1.25))
        let phase = min(1, max(0, (cue - 0.18) / 0.64))
        let sweep = phase * phase * (3 - 2 * phase)
        let lift = sin(.pi * cue) * 0.066
        let swivel = simd_quatf(angle: -0.46 * sweep, axis: [0, 1, 0])
        arm.orientation = swivel * simd_quatf(angle: -lift, axis: [1, 0, 0])
    }

    static func build(_ m: StudyMesh) {
        // Walnut sandwich plinth, rubber feet and a recessed powder-blue panel.
        for x: Float in [-0.167, 0.167] {
            for z: Float in [-0.129, 0.129] {
                m.pot([x, 0, z], 0.019, 0.023, 0.014, 0x282339)
            }
        }
        m.box([0, 0.017, 0], [0.399, 0.006, 0.319], 0x453449)
        m.box([0, 0.034, 0], [0.41, 0.028, 0.328], 0xA85433)
        m.box([0, 0.047, 0], [0.406, 0.004, 0.326], 0xFFB36C)
        m.box([0, 0.051, 0], [0.40, 0.008, 0.32], 0x5C96A0)
        m.box([-0.149, 0.034, 0.1645], [0.069, 0.012, 0.001], 0xF5CD87)
        let spindle = P(-0.048, 0.081, -0.008)
        platter(m, center: spindle, radius: 0.145, base: 0.055, top: 0.068, color: 0x253049)
        platter(m, center: spindle, radius: 0.144, base: 0.068, top: 0.076, color: 0xBFCEE0)

        // Start button and speed control.
        m.pot([0.153, 0.055, 0.123], 0.023, 0.023, 0.008, 0x1D283C)
        m.pot([0.153, 0.063, 0.123], 0.018, 0.016, 0.009, 0xFF895A)
        m.box([0.178, 0.056, 0.009], [0.008, 0.003, 0.108], 0x243551)
        for i in -3...3 {
            m.box([0.166, 0.056, 0.009 + 0.016 * Float(i)], [0.008, 0.003, 0.003], 0xE2DFBF)
        }
        m.box([0.178, 0.062, 0.015], [0.023, 0.009, 0.012], 0xE1D2BF)
        m.pot([0.109, 0.055, 0.125], 0.012, 0.012, 0.005, 0x1C2842)

        // Arm socket, cradle and spindle pin.
        m.pot([0.15, 0.055, -0.096], 0.036, 0.032, 0.019, 0x22334D)
        m.pot([0.15, 0.074, -0.096], 0.024, 0.019, 0.046, 0xCDD3C8)
        m.box([0.135, 0.077, 0.045], [0.017, 0.044, 0.012], 0x364459)
        m.pot(spindle, 0.005, 0.004, 0.013, 0xF7DBB4)

        m.startPart(.record, at: spindle)
        vinyl(m, center: spindle)

        m.startPart(.tonearm, at: [0.15, 0.105, -0.096])
        m.box([0.15, 0.105, -0.13], [0.036, 0.027, 0.032], 0x31354E)
        m.box([0.15, 0.105, -0.121], [0.037, 0.028, 0.003], 0xF8B561)
        m.beam([0.15, 0.105, -0.12], [0.137, 0.105, 0.061], 0.011, 0xEEECDE)
        m.beam([0.137, 0.105, 0.061], [0.12, 0.10, 0.09], 0.011, 0xEEECDE)
        m.box([0.12, 0.099, 0.091], [0.022, 0.017, 0.033], 0xE95835)
        m.box([0.12, 0.086, 0.095], [0.010, 0.010, 0.011], 0x20243C)

        m.startPart(.indicator, at: [0.109, 0.061, 0.125])
        m.emissive = true
        m.disc([0.109, 0.061, 0.125], 0.008, 0.008, 0x4FFFD8)
    }

    /// The rotating rim stays inside the stationary platter at any angle.
    private static func platter(_ m: StudyMesh, center: P, radius: Float, base: Float, top: Float, color: Int) {
        let rim = (0..<32).map { i in
            let a = Float(i) * .pi / 16
            return P(center.x + radius * cos(a), top, center.z - radius * sin(a))
        }
        let down = P(0, base - top, 0)
        for i in rim.indices {
            let a = rim[i], b = rim[(i + 1) % rim.count]
            m.face([a + down, b + down, b, a], color, shade: 0.68 + 0.22 * cos(Float(i) * .pi / 16))
        }
        m.face(rim, color, shade: 1)
    }

    private static func vinyl(_ m: StudyMesh, center: P) {
        // Grooves and two broken glints give the rotating surface a readable
        // direction at panel scale. The label is a small, asymmetric sunrise.
        platter(m, center: center, radius: 0.141, base: 0.076, top: 0.081, color: 0x12142C)
        func arc(_ r: Float, _ width: Float, _ range: Range<Int>, _ color: Int, _ height: Float) {
            func point(_ i: Int, _ radius: Float) -> P {
                let a = Float(i) * .pi / 20
                return center + [cos(a) * radius, height, sin(a) * radius]
            }
            for i in range {
                m.face([point(i, r), point(i, r + width), point(i + 1, r + width), point(i + 1, r)], color)
            }
        }
        for radius: Float in [0.065, 0.093, 0.12] { arc(radius, 0.002, 0..<40, 0x353B5F, 0.0004) }
        for start in [4, 24] {
            arc(0.054, 0.077, start..<(start + 3), 0x434968, 0.0008)
            arc(0.072, 0.058, (start + 4)..<(start + 5), 0x696B91, 0.0008)
        }
        m.disc(center + [0, 0.001, 0], 0.049, 0.049, 0xFE7147)
        m.disc(center + [-0.012, 0.0015, -0.016], 0.021, 0.021, 0xFFF297)
        m.box(center + [0, 0.0015, 0.012], [0.085, 0.001, 0.008], 0x762F6A)
        m.box(center + [0.004, 0.0015, 0.026], [0.055, 0.001, 0.006], 0xB53868)
    }
}
