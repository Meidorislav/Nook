import AppKit
import RealityKit

@MainActor
final class RoomScene {
    let root = Entity()
    private var objects: [UUID: Entity] = [:]
    private(set) var cities: [Wall: City] = [:]
    private var surfaces = Entity()
    private var prototypes: [ItemKind: Entity] = [:]
    private var lighting: Daylight?
    private var walls: [Wall: Entity] = [:]
    private let outline = Entity()
    private let edge = MeshResource.generateBox(size: 1)

    /// Build resources before modifying the visible graph. A failed edit leaves
    /// the previous room and its history intact.
    func display(_ layout: RoomLayout, orbit: OrbitCamera) throws {
        try layout.validate()
        let light = Daylight(layout)
        let shell = Entity()
        shell.addChild(try Shell.floor(light))
        var views: [Wall: City] = [:]
        // Chairs, plants and beds only affect floor contacts. A light or
        // opening change also affects the illumination on the opposite wall.
        var panels = walls
        if lighting?.windows != light.windows || lighting?.lamps != light.lamps {
            for wall in Wall.allCases { panels[wall] = try Shell.wall(wall, light: light) }
        }
        for wall in Wall.allCases {
            if light.windows.contains(where: { $0.wall == wall }) {
                let city = try cities[wall] ?? City()
                views[wall] = city
            }
        }
        var models: [UUID: Entity] = [:]
        var library = lighting?.strength == light.strength ? prototypes : [:]
        for item in layout.items where item.kind != .window {
            let prototype = try library[item.kind] ?? Study.make(item.kind, daylight: light.strength)
            library[item.kind] = prototype
            let model = prototype.clone(recursive: true)
            model.orientation = simd_quatf(angle: item.angle, axis: [0, 1, 0])
            model.position = item.position
            models[item.id] = model
            shell.addChild(model)
        }

        for opening in light.windows {
            if let city = views[opening.wall] {
                city.root.orientation = simd_quatf(angle: opening.angle, axis: [0, 1, 0])
                city.root.position = opening.position + city.root.orientation.act([0, 0, -0.02])
                shell.addChild(city.root)
            }
        }
        cities = views
        prototypes = library
        walls = panels
        for panel in panels.values { shell.addChild(panel) }
        lighting = light
        objects = models
        surfaces.removeFromParent()
        surfaces = shell
        root.addChild(shell)
        parallax(orbit)
    }

    func parallax(_ orbit: OrbitCamera) {
        for (wall, city) in cities {
            let angle = orbit.azimuth - (wall == .left ? Float.pi / 2 : 0)
            city.update(azimuth: angle, elevation: orbit.elevation)
        }
    }

    func preview(_ item: RoomItem?, valid: Bool = true) {
        outline.removeFromParent()
        guard let item else { return }
        let window = item.kind == .window
        if !window { objects[item.id]?.position = item.position }
        let w = item.kind.width + 0.06
        let h = (window ? item.kind.height : item.kind.depth) + 0.06
        let paint = UnlitMaterial(color: valid ? .systemMint : .systemRed)
        if outline.children.isEmpty {
            for _ in 0..<4 { outline.addChild(ModelEntity(mesh: edge, materials: [paint])) }
        }
        for (index, entity) in outline.children.enumerated() {
            let sign: Float = index % 2 == 0 ? 1 : -1
            entity.position = index < 2 ? [sign * w/2, 0, 0] : [0, sign * h/2, 0]
            entity.scale = index < 2 ? [0.026, h, 0.026] : [w, 0.026, 0.026]
            (entity as? ModelEntity)?.model?.materials = [paint]
        }
        let rotation = simd_quatf(angle: item.angle, axis: [0, 1, 0])
        let tilt = simd_quatf(angle: -.pi/2, axis: [1, 0, 0])
        outline.orientation = window ? rotation : rotation * tilt
        outline.position = item.position + rotation.act(window ? [0, 0, 0.11] : [0, 0.037, 0])
        root.addChild(outline)
    }
}
