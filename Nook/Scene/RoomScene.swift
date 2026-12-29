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
    private var geometry: [ItemKind: StudyMesh] = [:]
    private var relighting: Relighting?
    private var motion: RoomMotion?
    private var walls: [Wall: Entity] = [:]
    private let outline = Entity()
    private let edge = MeshResource.generateBox(size: 1)

    /// Build resources before modifying the visible graph. A failed edit leaves
    /// the previous room and its history intact.
    func display(_ layout: RoomLayout, orbit: OrbitCamera, preset: LightingPreset = .morning, sky: Atmosphere? = nil) throws {
        try layout.validate()
        var light = Daylight(layout, preset: preset, sky: sky)
        let next = Relighting(layout: layout, light: light)
        func castMesh(_ points: [SIMD3<Float>], indices: [UInt32], owner: Int) {
            next.casters.append(.init(points: points, indices: indices, owner: owner))
            light.cast(points, indices: indices, owner: owner)
        }
        var library = prototypes
        let objectsToLight = layout.items.enumerated().filter { !$0.element.kind.mounted }
        for (index, item) in objectsToLight {
            let pose = layout.pose(of: item)
            let kind = item.kind
            func world(_ p: SIMD3<Float>) -> SIMD3<Float> {
                let v = Pose.rotate(p.x, p.z, turns: pose.turns)
                return [pose.x + v.x, pose.y + p.y, pose.z + v.y]
            }
            if [.books, .headphones, .succulent].contains(kind) {
                if library[kind] == nil {
                    library[kind] = try Decor.make(kind, daylight: 1)
                }
                if let source = library[kind], !light.windows.isEmpty {
                    func cast(_ entity: Entity) {
                        if let model = entity.components[ModelComponent.self] {
                            for mesh in model.mesh.contents.models {
                                for part in mesh.parts {
                                    guard let indices = part.triangleIndices else { continue }
                                    let points = part.positions.map { world(entity.convert(position: $0, to: nil)) }
                                    castMesh(points, indices: Array(indices), owner: index)
                                }
                            }
                        }
                        for child in entity.children { cast(child) }
                    }
                    cast(source)
                }
            } else {
                let mesh = try geometry[kind] ?? Study.geometry(kind, daylight: 1)
                geometry[kind] = mesh
                if !light.windows.isEmpty && kind != .rug {
                    castMesh(mesh.vertices.map { world($0 * kind.scale) }, indices: mesh.indices, owner: index)
                }
            }
        }

        let shell = Entity()
        let floor = try Shell.floor(light)
        try next.bind(floor, .floor)
        shell.addChild(floor)
        var views: [Wall: City] = [:]
        var panels = walls
        // Every sunlit object can cast a silhouette on the opposite wall.
        if !light.canReuseWalls(from: relighting?.light) {
            for wall in Wall.allCases { panels[wall] = try Shell.wall(wall, light: light) }
        }
        for (wall, panel) in panels {
            try next.bind(panel, .wall(wall))
            if let corner = panel.children.first { try next.bind(corner, .corner) }
        }
        for wall in Wall.allCases where light.windows.contains(where: { $0.wall == wall }) {
            let retained = cities[wall]?.preset == preset ? cities[wall] : nil
            views[wall] = try retained ?? City(preset: preset)
        }
        var models: [UUID: Entity] = [:]
        for (index, item) in layout.items.enumerated() where item.kind != .window {
            let model: Entity
            let surface = SurfaceLight(light: light, pose: layout.pose(of: item), kind: item.kind, receiver: index)
            if let source = library[item.kind] {
                model = Entity()
                model.name = item.kind.title
                let child = source.clone(recursive: true)
                let sample = surface.sample([174, 174, 174], at: [0, item.kind.height / 2, 0])
                Decor.tint(child, sample: sample)
                next.bindImported(child, index: index)
                model.addChild(child)
            } else if item.kind == .poster {
                model = try Shell.poster(light, item: item)
                try next.bind(model, .poster(item))
            } else if let mesh = geometry[item.kind] {
                let children = layout.items.filter { $0.parentID == item.id && $0.kind != .tower }
                model = try mesh.model(name: item.kind.title, children: children, lighting: surface)
                try next.bind(model, .furniture(index, mesh.snapshot, children))
                model.scale = .init(repeating: item.kind.scale)
                model.name = item.kind.title
            } else {
                throw LayoutError.missingItem(item.kind.title)
            }
            let transform = layout.transform(item)
            model.orientation = simd_quatf(angle: transform.angle, axis: [0, 1, 0])
            model.position = transform.position
            models[item.id] = model
            shell.addChild(model)
        }

        let nextMotion = try RoomMotion(layout: layout, objects: models, root: shell, light: light)
        relighting?.cancel()
        relighting = next
        next.motion = nextMotion
        motion = nextMotion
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
        self.layout = layout
        objects = models
        surfaces.removeFromParent()
        surfaces = shell
        root.addChild(shell)
        parallax(orbit)
    }

    func pause() { relighting?.cancel() }

    func animate(_ sky: Atmosphere, time: TimeInterval) {
        for city in cities.values { city.animate(sky, time: time, acrossCorner: cities.count > 1) }
        motion?.animate(sky, time: time)
        relighting?.update(sky)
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
