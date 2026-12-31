import AppKit
import RealityKit
import simd

/// Integrate speed over visible time. A new CPU sample should never move
/// a blade backwards or cause a jump proportional to the room's uptime.
struct FanDrive {
    private var previous: TimeInterval?
    private var boost: Float = 0
    private var extraTime: Double = 0

    mutating func advance(to time: TimeInterval, load: Float?) -> Float {
        let delta = time - (previous ?? time)
        previous = time
        if delta < 0 {
            boost = 0
            extraTime = 0
        } else if delta > 0 {
            let target = load.flatMap { $0.isFinite ? min(1, max(0, ($0 - 0.18) / 0.82)) : nil } ?? 0
            let dt = min(0.1, delta)
            boost += (target - boost) * (1 - exp(-3 * Float(dt)))
            // Keep seven blades below half a blade pitch per frame at
            // 30 fps. Above that the apparent rotation can reverse.
            extraTime += dt * Double(boost) * 2.1
        }
        // Both rates (3.4 and 3.8) repeat after 10π seconds.
        return Float((time + extraTime).truncatingRemainder(dividingBy: 10 * .pi))
    }
}

/// One set of bindings per assembled layout. Only dust lives in room space.
/// The remaining effects inherit their owner's translation, rotation and scale.
@MainActor
final class RoomMotion {
    private typealias Point = SIMD3<Float>
    private var leaves: [Entity] = []
    private var fans: [(rotor: Entity, light: Entity)] = []
    private var screens: [(first: Entity, second: Entity, cursor: Entity, badge: Entity)] = []
    private var steam: [[Entity]] = []
    private var decks: [UUID: Turntable] = [:]
    private let sunbeam = Entity()
    private var dust: [(mote: Entity, origin: Point)] = []
    private let hasWindow: Bool
    private var fanDrive = FanDrive()
    private var lastBrightness: Float?
    private var characterCounts: [Float] = []

    init(layout: RoomLayout, objects: [UUID: Entity], root: Entity, light: Daylight,
         previous: RoomMotion? = nil) throws {
        hasWindow = !light.openings.isEmpty
        let effects = light.switches.appearance.effects
        for item in layout.items {
            guard let object = objects[item.id] else { continue }
            switch item.kind {
            case .plant:
                if let crown = object.findEntity(named: StudyMesh.Joint.leaves.rawValue) { leaves.append(crown) }
            case .tower:
                let blades = object.children.filter { $0.name == StudyMesh.Joint.rotor.rawValue }
                let rings = object.children.filter { $0.name == StudyMesh.Joint.ring.rawValue }
                for (rotor, ring) in zip(blades, rings) {
                    ring.isEnabled = light.switches.appearance.pcLight != .off
                    fans.append((rotor, ring))
                }
            case .turntable:
                decks[item.id] = Turntable(object: object, playing: light.switches.playing.contains(item.id),
                                           previous: previous?.decks[item.id])
            case .monitor:
                guard light.switches.display(for: item) == .code else { continue }
                let mesh = MeshResource.generateBox(size: 1)
                func bar(_ name: String, _ color: NSColor) -> Entity {
                    let intensity = CGFloat(light.switches.screenLevel)
                    let tint = intensity == 1 ? color : color.blended(withFraction: 1 - intensity, of: .black) ?? color
                    let part = ModelEntity(mesh: mesh, materials: [UnlitMaterial(color: tint)])
                    part.name = name
                    object.addChild(part)
                    return part
                }
                let badge = try Self.badge()
                object.addChild(badge)
                let line = bar("Code", .init(srgbRed: 0.94, green: 0.58, blue: 0.35, alpha: 1))
                let next = bar("Code", .init(srgbRed: 0.32, green: 0.81, blue: 0.74, alpha: 1))
                let cursor = bar("Caret", .white)
                cursor.scale = [0.009, 0.026, 0.002]
                characterCounts.append(-1)
                screens.append((line, next, cursor, badge))
            case .mug where effects:
                let mesh = MeshResource.generateCylinder(height: 1, radius: 0.5)
                let steps = 9
                for _ in 0..<2 {
                    steam.append((0..<steps).map { row in
                        var vapor = UnlitMaterial(color: .white)
                        let opacity = 0.40 * (1 - Float(row) / Float(steps))
                        vapor.blending = .transparent(opacity: .init(floatLiteral: opacity))
                        let part = ModelEntity(mesh: mesh, materials: [vapor])
                        part.name = "Steam"
                        object.addChild(part)
                        return part
                    })
                }
            default:
                break
            }
        }
        if hasWindow && effects {
            sunbeam.name = "Sunlit dust"
            root.addChild(sunbeam)
            relight(light)
        }
        animate(light.sky, time: 0)
        if let previous { fanDrive = previous.fanDrive }
    }

    func relight(_ light: Daylight) {
        guard hasWindow, light.switches.appearance.effects else { return }
        if light.strength == 0 || light.sky.cloud >= 0.8 {
            for particle in dust { particle.mote.removeFromParent() }
            dust.removeAll()
            return
        }
        // A low-discrepancy sequence gives reproducible positions. Reject
        // samples behind walls, mullions and furniture using the shadow maps.
        var count = 0
        let limit = min(32, 16 * light.openings.count)
        for i in 1...640 {
            func sample(_ step: Float) -> Float {
                let v = Float(i) * step
                return v - floor(v)
            }
            let p = Point((sample(0.75488) - 0.5) * 3.9, 0.2 + sample(0.56984) * 2.2,
                          (sample(0.41421) - 0.5) * 3.9)
            guard light.sunlight(at: p) > 0.6 else { continue }
            if count == dust.count {
                let mote = dust.first?.mote.clone(recursive: false) ?? ModelEntity(
                    mesh: .generateSphere(radius: 0.008),
                    materials: [UnlitMaterial(color: .init(srgbRed: 1, green: 0.96, blue: 0.73, alpha: 1))])
                sunbeam.addChild(mote)
                dust.append((mote, p))
            }
            dust[count].origin = p
            count += 1
            if count == limit { break }
        }
        while dust.count > count { dust.removeLast().mote.removeFromParent() }
    }

    func animate(_ sky: Atmosphere, time: TimeInterval, cpuLoad: Float? = nil) {
        let t = Float(time)
        for deck in decks.values { deck.animate(at: time) }
        for (i, crown) in leaves.enumerated() {
            let gust = t * 1.27 + Float(i) * 1.94
            let amplitude: Float = 0.014 + (hasWindow ? 0.046 * sky.wind : 0)
            let sway = sin(gust) + 0.27 * sin(2.4 * gust)
            let bend = simd_quatf(angle: amplitude * sway, axis: [0, 0, 1])
            crown.orientation = bend * simd_quatf(angle: amplitude * 0.62 * cos(gust), axis: [1, 0, 0])
        }
        let rotation = fanDrive.advance(to: time, load: cpuLoad)
        for (i, fan) in fans.enumerated() {
            let rate: Float = i.isMultiple(of: 2) ? 3.4 : 3.8
            fan.rotor.orientation = simd_quatf(angle: -rotation * rate, axis: [0, 0, 1])
            fan.light.components.set(OpacityComponent(opacity: 0.76 + 0.23 * sin(1.48 * t - Float(i) * 0.46)))
        }
        for (i, parts) in steam.enumerated() {
            let sign: Float = i.isMultiple(of: 2) ? 1 : -1
            let phase = Float(i) * 2.4 - 2.8 * t
            func point(_ row: Int) -> Point {
                let h = Float(row) / Float(parts.count)
                let curl = phase + 7 * h
                let x = -0.032 + sign * 0.021 + h * (0.024 * sin(curl) + 0.025 * sin(t))
                return [x, 0.149 + h * (0.22 + sign * 0.029), h * 0.027 * cos(curl)]
            }
            var p = point(0)
            for (row, part) in parts.enumerated() {
                let q = point(row + 1)
                let width = 0.011 + 0.0014 * Float(row)
                let rotation = simd_quatf(from: Point(0, 1, 0), to: simd_normalize(q - p))
                part.transform = Transform(scale: [width, simd_distance(p, q) * 1.06, width],
                                           rotation: rotation, translation: (p + q) / 2)
                p = q
            }
        }
        typeCode(sky, time: t)
        guard !dust.isEmpty else { return }
        let brightness = (sky.day + sky.gold) * (1 - sky.cloud)
        if brightness != lastBrightness {
            lastBrightness = brightness
            sunbeam.isEnabled = brightness > 0.03
            sunbeam.components.set(OpacityComponent(opacity: 0.62 * brightness))
        }
        guard brightness > 0.03 else { return }
        // Key the motion by position so a changing shadow only affects
        // samples that enter or leave the light.
        for particle in dust {
            let a = particle.origin.x * 6.7 + t * 0.62
            let b = particle.origin.z * 5.3 + t * 0.38
            let position = particle.origin + Point(0.074 * cos(b), 0.11 * sin(a), 0.053 * sin(b))
            particle.mote.transform = Transform(scale: .init(repeating: 0.8 + 0.36 * sin(a + b)),
                                                rotation: simd_quatf(), translation: position)
        }
    }

    private func typeCode(_ sky: Atmosphere, time: Float) {
        for (i, screen) in screens.enumerated() {
            let t = (time + 2.3 * Float(i)).truncatingRemainder(dividingBy: 9)
            // Pause to read, then erase both lines before the next sentence.
            let count = floor(max(0, min(29, (t - 0.6) * 6, (8.5 - t) * 14)))
            if characterCounts[i] != count {
                characterCounts[i] = count
                let width = min(17, count) * 0.018
                let tail = max(0, count - 17) * 0.018
                func line(_ bar: Entity, _ x: Float, _ y: Float, _ length: Float) {
                    bar.isEnabled = length > 0
                    bar.position = [x + length/2, y, 0.010]
                    bar.scale = [max(0.001, length), 0.013, 0.002]
                }
                line(screen.first, -0.205, 0.239, width)
                line(screen.second, -0.17, 0.197, tail)
                screen.cursor.position = tail > 0 ? [-0.157 + tail, 0.197, 0.010] : [-0.192 + width, 0.239, 0.010]
            }
            let blink = sin(t * 2 * .pi) > -0.18
            if screen.cursor.isEnabled != blink { screen.cursor.isEnabled = blink }
            let progress = sky.eventProgress
            let visible = sky.event == .monitor && progress > 0 && progress < 1
            if screen.badge.isEnabled != visible { screen.badge.isEnabled = visible }
            if visible {
                screen.badge.position = [0.32, 0.255 + progress * 0.14, 0.014]
                screen.badge.scale = .init(repeating: min(1, sin(progress * .pi) * 4))
            }
        }
    }

    /// The occasional on-screen heart is local artwork, like all the code bars.
    private static func badge() throws -> Entity {
        let icon = StudyMesh(daylight: 1)
        icon.emissive = true
        icon.face([[-0.06, 0, 0], [0, -0.06, 0], [0.06, 0, 0]], 0xF7797E)
        for x: Float in [-0.03, 0.03] {
            icon.box([x, 0.014, 0], [0.06, 0.028, 0.001], 0xF7797E)
            icon.box([x, 0.036, 0], [0.03, 0.016, 0.001], 0xF7797E)
        }
        return try icon.model(name: "Heart", children: [])
    }
}
