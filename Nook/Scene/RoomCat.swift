import AppKit
import RealityKit
import simd

/// A rig, contact patch and simulation tied to one saved instance.
@MainActor
final class RoomCat {
    let root = Entity()
    let rig: CatRig
    let coat: CatCoat
    private let shadow: ModelEntity
    private(set) var brain: CatBrain
    private var lastTime: TimeInterval?
    private var lastTransform: (position: SIMD3<Float>, yaw: Float, scale: Float)?
    private var lastOpacity: Float?
    private var resting = true
    private var lightTint = SIMD3<Float>.one
    private var lastFrame: CatFrame?

    init(layout: RoomLayout, item: RoomItem, light: Daylight, continuing: CatBrain? = nil) throws {
        coat = item.coat ?? .ginger
        rig = try CatRig(coat: coat)
        shadow = try Self.contact()
        brain = continuing ?? CatBrain(navigation: CatNavigation(layout: layout, cat: item), seed: .random(in: 0...UInt64.max))
        root.name = ItemKind.cat.title
        root.addChild(shadow)
        root.addChild(rig.root)
        render(light, delta: 0, highlighted: false)
    }

    var focus: SIMD3<Float> { root.position + [0, resting ? 0.19 : 0.28, 0] }
    var hitBox: (center: SIMD3<Float>, half: SIMD3<Float>) {
        let w: Float = resting ? 0.39 : 0.21
        let d: Float = resting ? 0.30 : 0.35
        let h: Float = resting ? 0.18 : 0.295
        let x = abs(cos(brain.yaw)), z = abs(sin(brain.yaw))
        return (root.position + SIMD3(0, h, 0) * brain.scale,
                SIMD3(x*w + z*d, h, z*w + x*d) * brain.scale)
    }

    func request(_ command: CatBrain.Request) {
        brain.request(command)
    }

    // Placement previews can move the root independently of the rig.
    func invalidatePlacement() { lastTransform = nil }

    func reset(_ light: Daylight) {
        invalidatePlacement()
        brain = CatBrain(navigation: brain.navigation, seed: .random(in: 0...UInt64.max))
        lastTime = nil
        lastFrame = nil
        render(light, delta: 0, highlighted: false)
    }

    func animate(_ light: Daylight, sky: Atmosphere, time: TimeInterval,
                 gaze: SIMD2<Float>?, active: Bool, highlighted: Bool, roaming: Bool = true) {
        let delta = min(0.1, max(0, Float(time - (lastTime ?? time))))
        lastTime = time
        brain.roaming = roaming
        brain.closedWindows = light.closedWindows
        brain.tick(delta, sky: sky, attention: gaze, autonomous: active)
        render(light, delta: delta, highlighted: highlighted)
    }

    private func render(_ light: Daylight, delta: Float, highlighted: Bool) {
        var frame = brain.frame
        resting = frame.action == .sleeping
        if lastTransform?.position != brain.position || lastTransform?.yaw != brain.yaw ||
            lastTransform?.scale != brain.scale {
            lastTransform = (brain.position, brain.yaw, brain.scale)
            root.transform = Transform(scale: .init(repeating: brain.scale),
                                       rotation: simd_quatf(angle: brain.yaw, axis: [0, 1, 0]),
                                       translation: brain.position)
        }
        let sample = light.illuminate([176, 176, 176], at: focus)
        let target = simd_clamp(sample / 215 + SIMD3(0.18, 0.16, 0.15),
                                [0.72, 0.63, 0.70], [1.19, 1.16, 1.12])
        lightTint += (target - lightTint) * (delta > 0 ? 1 - exp(-10*delta) : 1)
        frame.tint = lightTint * (highlighted ? 1.16 : 1)
        guard frame != lastFrame else { return }
        lastFrame = frame
        rig.animate(frame)

        let lift = max(0, brain.position.y - brain.ground)
        let airborne = frame.action == .jumping && frame.progress > 0.18 && frame.progress < 0.82
        // Fade before the center crosses the edge of a raised surface.
        let flight = min(1, max(0, (frame.progress - 0.18) / 0.64))
        let visibility = airborne ? max(0, 1 - 4.8 * min(flight, 1-flight)) : 1
        if shadow.isEnabled != (visibility > 0) { shadow.isEnabled = visibility > 0 }
        if shadow.isEnabled {
            let point = SIMD3<Float>(0, 0.005 - lift / brain.scale, 0)
            if shadow.position != point { shadow.position = point }
            let small = brain.spot.kind == .window || brain.spot.kind == .chair
            let length: Float = small ? 0.56 : 0.87
            let size: SIMD3<Float> = resting ? [0.98, 1, 0.75] : [0.61, 1, length]
            let scale = shadow.scale
            let next = scale + (size - scale) * (delta > 0 ? 1 - exp(-8*delta) : 1)
            if next != scale { shadow.scale = next }
            let opacity = visibility * (resting ? 0.78 : 0.57)
            if opacity != lastOpacity {
                lastOpacity = opacity
                shadow.components.set(OpacityComponent(opacity: opacity))
            }
        }
    }

    private static func contact() throws -> ModelEntity {
        let n = 64
        var rgba = [UInt8]()
        for y in 0..<n {
            for x in 0..<n {
                let v = (SIMD2(Float(x), Float(y)) + SIMD2(repeating: 0.5)) / 32 - SIMD2.one
                let t = max(0, 1 - simd_length_squared(v))
                rgba += [15, 6, 28, UInt8(220 * t * t)]
            }
        }
        guard let data = CGDataProvider(data: Data(rgba) as CFData),
              let image = CGImage(width: n, height: n, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: n * 4,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: .init(rawValue: CGImageAlphaInfo.last.rawValue),
                                  provider: data, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
        else { throw CocoaError(.coderInvalidValue) }
        let texture = try TextureResource(image: image, options: .init(semantic: .color, mipmapsMode: .none))
        var material = UnlitMaterial(applyPostProcessToneMap: false)
        material.color = .init(texture: .init(texture))
        material.blending = .transparent(opacity: .init(floatLiteral: 1))
        return ModelEntity(mesh: .generatePlane(width: 1, depth: 1), materials: [material])
    }
}
