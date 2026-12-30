import AppKit
import Metal
import RealityKit
import simd

/// One draw for the whole animal. The skeleton deforms the same indexed
/// surface throughout a pose change. Rigid features follow the skull, while
/// the spine, legs and tail skin over several joints.
@MainActor
final class CatRig {
    let root = Entity()
    private let mesh: LowLevelMesh
    private let model: ModelEntity
    private var skin = CatArt()
    private var previous: CatPose?
    private var source: CatPose?
    private var lastAction: CatAction?
    private var transition: Float = 0
    private var color = SIMD3<Float>.one
    private var lastFrame: CatFrame?

    init(coat: CatCoat) throws {
        let start = CatPose(CatFrame())
        skin.pose(start)
        let count = skin.vertices.count
        mesh = try LowLevelMesh(descriptor: .init(vertexCapacity: count, vertexAttributes: [
            .init(semantic: .position, format: .float3, offset: 0),
            .init(semantic: .uv0, format: .float2, offset: 16)
        ], vertexLayouts: [.init(bufferIndex: 0, bufferStride: MemoryLayout<CatArt.Vertex>.stride)],
        indexCapacity: count, indexType: .uint16))
        mesh.withUnsafeMutableIndices { bytes in
            let indices = bytes.bindMemory(to: UInt16.self)
            for i in indices.indices { indices[i] = UInt16(i) }
        }
        mesh.parts.replaceAll([.init(indexCount: count, bounds: .init(min: [-0.55, -0.02, -0.85],
                                                                    max: [0.55, 0.85, 0.65]))])
        var material = UnlitMaterial(applyPostProcessToneMap: false)
        material.color = .init(texture: .init(try CatArt.palette(coat)))
        material.faceCulling = .none
        model = ModelEntity(mesh: try MeshResource(from: mesh), materials: [material])
        model.name = "Coat"
        root.addChild(model)
        updateSkin()
    }

    private func updateSkin() {
        precondition(skin.vertices.count == mesh.vertexCapacity)
        mesh.replaceUnsafeMutableBytes(bufferIndex: 0) { bytes in
            skin.vertices.withUnsafeBytes { bytes.copyMemory(from: $0) }
        }
    }

    func animate(_ frame: CatFrame) {
        guard frame != lastFrame else { return }
        var pose = CatPose(frame)
        if frame.time == 0 {
            previous = nil
            source = nil
        }
        if frame.action != lastAction {
            source = previous
            transition = frame.time
            lastAction = frame.action
        }
        if let source {
            let duration: Float = frame.action == .jumping ? 0.12 : max(source.sleep, pose.sleep) > 0.1 ? 0.48 : 0.22
            let fraction = (frame.time - transition) / duration
            if (0..<1).contains(fraction) {
                pose.blend(from: source, amount: CatPose.ease(fraction))
            } else {
                self.source = nil
            }
        }
        previous = pose
        lastFrame = frame
        skin.pose(pose)
        updateSkin()
        if simd_distance_squared(frame.tint, color) > 0.00015,
           var material = model.model?.materials.first as? UnlitMaterial {
            color = frame.tint
            material.color.tint = NSColor(srgbRed: CGFloat(color.x), green: CGFloat(color.y),
                                          blue: CGFloat(color.z), alpha: 1)
            model.model?.materials = [material]
        }
    }
}

struct CatPose {
    typealias P = SIMD3<Float>
    var hip: P = [0, 0.278, -0.155]
    var shoulder: P = [0, 0.290, 0.102]
    var head: P = [0, 0.390, 0.223]
    var angles = P.zero
    var feet: [P] = [[-0.065, 0, 0.148], [0.065, 0, 0.148], [-0.078, 0, -0.132], [0.078, 0, -0.132]]
    var sleep: Float = 0
    var sit: Float = 0
    var breath: Float = 0
    var ear: Float = 0
    var eyelid: Float = 1
    var tail: Float = 0
    var curl: Float = 0
    var lick: Float = 0

    static func ease(_ x: Float) -> Float {
        let x = min(1, max(0, x))
        return x * x * (3 - 2 * x)
    }

    init(_ frame: CatFrame) {
        let t = frame.time, p = frame.progress
        let cycle = Float.pi * 2
        let blink = t.truncatingRemainder(dividingBy: 4.7)
        eyelid = Self.ease(min(abs(blink - 2.1), abs(blink - 2.37) + 0.03) / 0.10)
        let twitch = t.truncatingRemainder(dividingBy: 3.8) - 0.95
        ear = sin(twitch * 28) * exp(-44 * twitch * twitch)
        tail = sin(t * 1.75) + 0.25 * sin(t * 3.1)
        curl = sin(t * 2.4)
        angles = [0.07 + 0.025 * sin(t * 1.1), 0.15 * sin(t * 1.24), 0.04 * sin(t * 1.65)]
        breath = sin(t * 2.65)

        switch frame.action {
        case .sleeping:
            sleep = 1
            breath = sin(t * 2.04)
            hip = [0.158, 0.146, -0.066]
            shoulder = [-0.138, 0.141, -0.094]
            head = [-0.174, 0.153, 0.096]
            angles = [-0.012, 0.04, 0.072]
            feet = [[-0.242, 0, 0.165], [-0.123, 0, 0.171], [-0.023, 0, 0.085], [0.048, 0, 0.057]]
            eyelid = 0
        case .walking:
            // The stance phase advances exactly opposite the room motion.
            // Hind paws anticipate the corresponding forepaw by a quarter beat.
            for i in feet.indices {
                let offset = Float(i % 2) * 0.5 + (i >= 2 ? 0.24 : 0)
                let f = frame.stride + offset - floor(frame.stride + offset)
                let stance: Float = 0.58
                let u = (f - stance) / (1 - stance)
                let step = Self.ease(u) - f
                feet[i].z += (stance / 2 + step) * 0.47
                feet[i].y = 0.066 * max(0, sin(.pi * Self.ease(u)))
            }
            let a = frame.stride * cycle
            shoulder.y += 0.011 * cos(2 * a)
            hip.y -= 0.010 * cos(2 * a)
            shoulder.x += 0.011 * sin(a)
            hip.x -= 0.012 * sin(a)
            head.y += 0.008 * cos(2 * a - 0.6) - 0.03
            angles.x -= 0.09
        case .sitting, .lookingOutside, .grooming:
            sit = 1
            hip = [0, 0.123, -0.092]
            shoulder = [0, 0.314, 0.066]
            head = [0, 0.461, 0.117]
            feet[2].z = 0.003
            feet[3].z = 0.003
            feet[2].x = -0.112
            feet[3].x = 0.112
            if frame.action == .lookingOutside {
                angles.x += 0.23 + 0.06 * sin(t * 2)
                angles.y += 0.33 * sin(t * 0.77)
                ear += 0.34
            } else if frame.action == .grooming {
                let w = Self.ease(p * 7) * Self.ease((1 - p) * 7)
                lick = w * (0.5 + 0.5 * sin(frame.elapsed * 9))
                head += P(-0.027, -0.032, 0.008) * w
                angles += P(-0.39, -0.31, 0.15) * w + P(-0.24, 0, 0) * lick
                feet[0] += P(-0.009, 0.197 + 0.034 * lick, 0.10) * w
                eyelid *= 1 - 0.88 * lick
            }
        case .stretching:
            let w = Self.ease(p * 3.2) * Self.ease((1 - p) * 4.2)
            hip.y += 0.052 * w
            shoulder += P(0, -0.173, 0.027) * w
            head += P(0, -0.210, 0.051) * w
            feet[0].z += 0.237 * w
            feet[1].z += 0.226 * w
            angles.x += 0.12 * w
            eyelid *= 1 - w
        case .jumping:
            let crouch = sin(.pi * Self.ease(p / 0.18)) + 0.7 * sin(.pi * Self.ease((p - 0.82) / 0.18))
            let flight = Self.ease((p - 0.18) / 0.64)
            let reach = sin(.pi * flight)
            shoulder.y += 0.067 * sin(cycle * flight) - 0.092 * crouch
            hip.y -= 0.058 * sin(cycle * flight) + 0.115 * crouch
            head.y += 0.135 * sin(cycle * flight) - 0.084 * crouch
            tail *= 1 - 0.67 * reach
            for i in feet.indices {
                let front = i < 2
                feet[i].y += (front ? 0.139 : 0.083) * reach
                feet[i].z += (front ? 0.211 : -0.202) * reach
            }
            angles.x += 0.24 * sin(cycle * flight)
        case .playing:
            let spring = sin(frame.elapsed * 6.5)
            let strike = Self.ease(0.35 + 0.68 * spring)
            shoulder.y -= 0.053 + 0.044 * strike
            head.y -= 0.056 + 0.041 * strike
            angles += [-0.20, -0.24, -0.13 * spring]
            feet[0] += [-0.061 * spring, 0.148 - 0.104 * strike, 0.092 + 0.161 * strike]
            tail *= 1.5
        case .reactingToUser:
            let perk = exp(-frame.elapsed * 1.8)
            head.y += 0.045 * perk
            angles += [0.19, 0, 0.21 * sin(frame.elapsed * 4.5)]
            ear += 0.47
            tail *= 1.45
        case .idle: break
        }
        if frame.action != .sleeping {
            angles.x += frame.look.y
            angles.y += frame.look.x
            angles.x = min(0.63, max(-0.66, angles.x))
            angles.y = min(1.05, max(-1.05, angles.y))
        }
        shoulder.y += 0.005 * breath
        head.y += (sleep > 0 ? 0.002 : 0.004) * breath
    }

    mutating func blend(from a: Self, amount f: Float) {
        func mix<T: SIMD>(_ x: T, _ y: T) -> T where T.Scalar == Float { x + (y - x) * f }
        func lerp(_ x: Float, _ y: Float) -> Float { x + (y - x) * f }
        hip = mix(a.hip, hip)
        shoulder = mix(a.shoulder, shoulder)
        head = mix(a.head, head)
        angles = mix(a.angles, angles)
        for i in feet.indices { feet[i] = mix(a.feet[i], feet[i]) }
        sleep = lerp(a.sleep, sleep)
        sit = lerp(a.sit, sit)
        eyelid = lerp(a.eyelid, eyelid)
        ear = lerp(a.ear, ear)
        tail = lerp(a.tail, tail)
        lick = lerp(a.lick, lick)
    }
}
