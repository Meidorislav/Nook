import AppKit
import RealityKit

@MainActor
final class RoomScene {
    let root = Entity()
    private var layout = RoomLayout(items: [])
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
            let children = layout.items.filter {
                item.kind != .books && $0.parentID == item.id && $0.kind != .tower
            }
            let model: Entity
            if children.isEmpty, let prototype = library[item.kind] {
                model = prototype.clone(recursive: true)
            } else {
                switch item.kind {
                case .poster:
                    model = try Shell.poster(light)
                case .books, .headphones, .succulent:
                    // Keep the USD root transform, including the Z-up conversion.
                    model = Entity()
                    model.name = item.kind.title
                    model.addChild(try Decor.make(item.kind, daylight: light.strength))
                default:
                    model = try Study.make(item.kind, daylight: light.strength, children: children)
                }
                if children.isEmpty { library[item.kind] = model.clone(recursive: true) }
            }
            let transform = layout.transform(item)
            model.orientation = simd_quatf(angle: transform.angle, axis: [0, 1, 0])
            model.position = transform.position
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
        self.layout = layout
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
        let preview = layout.replacing(item)
        let wall = item.kind.mounted
        for id in preview.subtree(item.id) {
            guard let object = objects[id], let candidate = preview.item(id) else { continue }
            let pose = preview.transform(candidate)
            object.position = pose.position
            object.orientation = simd_quatf(angle: pose.angle, axis: [0, 1, 0])
        }
        let pose = preview.transform(item)
        let stroke: Float = min(0.026, item.kind.width * 0.10)
        let w = item.kind.width + stroke * 2
        let h = (wall ? item.kind.height : item.kind.depth) + stroke * 2
        let paint = UnlitMaterial(color: valid ? .systemMint : .systemRed)
        if outline.children.isEmpty {
            for _ in 0..<4 { outline.addChild(ModelEntity(mesh: edge, materials: [paint])) }
        }
        for (index, entity) in outline.children.enumerated() {
            let sign: Float = index % 2 == 0 ? 1 : -1
            entity.position = index < 2 ? [sign * w/2, 0, 0] : [0, sign * h/2, 0]
            entity.scale = index < 2 ? [stroke, h, stroke] : [w, stroke, stroke]
            (entity as? ModelEntity)?.model?.materials = [paint]
        }
        let rotation = simd_quatf(angle: pose.angle, axis: [0, 1, 0])
        let tilt = simd_quatf(angle: -.pi/2, axis: [1, 0, 0])
        outline.orientation = wall ? rotation : rotation * tilt
        let padding: Float = item.parentID == nil ? 0.037 : stroke
        outline.position = pose.position + rotation.act(wall ? [0, 0, item.depth + 0.01] : [0, padding, 0])
        root.addChild(outline)
    }
}
