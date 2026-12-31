import AppKit
import RealityKit

@MainActor
final class RoomScene {
    let root = Entity()
    private var layout = RoomLayout(items: [])
    private var objects: [UUID: Entity] = [:]
    private(set) var cities: [Wall: City] = [:]
    private(set) var dressings: [UUID: WindowDressing] = [:]
    var hasDaylight: Bool { relighting?.light.openings.isEmpty == false }
    private var surfaces = Entity()
    private var prototypes: [ItemKind: Entity] = [:]
    private struct Shape: Hashable {
        let kind: ItemKind
        let variant: Int
    }
    private var geometry: [Shape: StudyMesh] = [:]
    private var depths: [Wall: Float] = [:]
    private(set) var cats: [UUID: RoomCat] = [:]
    private(set) var hovered: UUID?
    private var highlight: Entity?
    var attention: SIMD2<Float>?
    var activeCat: UUID?
    private(set) var editing = false
    private var nudge: (model: Entity, origin: SIMD3<Float>)?
    private var relighting: Relighting?
    private var motion: RoomMotion?
    private var walls: [Wall: Entity] = [:]
    private let outline = Entity()
    private let edge = MeshResource.generateBox(size: 1)

    /// Build resources before modifying the visible graph. A failed edit leaves
    /// the previous room and its history intact.
    func display(_ layout: RoomLayout, orbit: OrbitCamera, preset: LightingPreset = .morning,
                 sky: Atmosphere? = nil, switches: RoomSwitches = RoomSwitches()) throws {
        try layout.validate()
        var light = Daylight(layout, preset: preset, sky: sky, switches: switches)
        let next = Relighting(layout: layout, light: light)
        func castMesh(_ points: [SIMD3<Float>], indices: [UInt32], owner: Int) {
            next.casters.append(.init(points: points, indices: indices, owner: owner))
            light.cast(points, indices: indices, owner: owner)
        }
        var library = prototypes
        func shape(_ item: RoomItem) -> Shape {
            Shape(kind: item.kind, variant: switches.variant(for: item))
        }
        let castShadows = switches.appearance.shadows && !light.openings.isEmpty
        let objectsToLight = layout.items.enumerated().filter { !$0.element.kind.mounted && $0.element.kind != .cat }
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
                if let source = library[kind], castShadows {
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
                let mesh = try geometry[shape(item)] ?? Study.geometry(kind, daylight: 1, variant: switches.variant(for: item))
                geometry[shape(item)] = mesh
                if castShadows && kind != .rug {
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
        let ledges = Dictionary(uniqueKeysWithValues: light.windows.map {
            ($0.wall, CatNavigation.shelfDepth(for: $0, in: layout))
        })
        if ledges != depths || !light.canReuseWalls(from: relighting?.light) {
            for wall in Wall.allCases {
                panels[wall] = try Shell.wall(wall, light: light, depth: ledges[wall] ?? 0.09)
            }
        }
        for (wall, panel) in panels {
            try next.bind(panel, .wall(wall, ledges[wall] ?? 0.09))
            if let corner = panel.children.first { try next.bind(corner, .corner) }
        }
        for wall in Wall.allCases where light.windows.contains(where: { $0.wall == wall }) {
            let retained = cities[wall].flatMap { $0.isAnimated || $0.preset == preset ? $0 : nil }
            views[wall] = try retained ?? City(preset: preset)
        }
        var fabrics: [UUID: WindowDressing] = [:]
        for window in light.windows where window.curtains == true || window.stringLights == true {
            let old = self.layout.item(window.id)
            let reuse = old?.curtains == window.curtains && old?.stringLights == window.stringLights
            if reuse, let existing = dressings[window.id] {
                fabrics[window.id] = existing
            } else {
                fabrics[window.id] = try WindowDressing(curtains: window.curtains == true,
                                                       lights: window.stringLights == true)
            }
        }
        var models: [UUID: Entity] = [:]
        var pets: [UUID: RoomCat] = [:]
        for (index, item) in layout.items.enumerated() where item.kind != .window {
            if item.kind == .cat {
                let existing = self.layout == layout ? cats[item.id] : nil
                let recolored = self.layout.replacing(item) == layout && self.layout.item(item.id)?.coat != item.coat
                let cat = try existing ?? RoomCat(layout: layout, item: item, light: light,
                                                  continuing: recolored ? cats[item.id]?.brain : nil)
                pets[item.id] = cat
                models[item.id] = cat.root
                continue
            }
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
            } else if let mesh = geometry[shape(item)] {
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

        let nextMotion = try RoomMotion(layout: layout, objects: models, root: shell, light: light, previous: motion)
        hover(nil)
        cancelNudge()
        cats = pets
        depths = ledges
        for pet in pets.values { shell.addChild(pet.root) }
        relighting?.cancel()
        relighting = next
        next.motion = nextMotion
        motion = nextMotion
        dressings = fabrics
        for opening in light.windows {
            if let trim = dressings[opening.id] {
                trim.root.orientation = simd_quatf(angle: opening.angle, axis: [0, 1, 0])
                trim.root.position = opening.position
                shell.addChild(trim.root)
            }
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

    var awaitingFrame: Bool {
        (!cities.isEmpty && CitySurface.ready == nil) || relighting?.awaitingFrame == true
    }

    func pause() {
        if case .success(let pipeline) = CitySurface.ready { pipeline.allowEviction() }
        hover(nil)
        relighting?.cancel()
    }

    func animate(_ sky: Atmosphere, time: TimeInterval, cpuLoad: Float? = nil, roaming: Bool = true) {
        for city in cities.values { city.animate(sky, time: time, acrossCorner: cities.count > 1) }
        motion?.animate(sky, time: time, cpuLoad: cpuLoad)
        relighting?.update(sky)
        guard let light = relighting?.light else { return }
        for (id, trim) in dressings {
            trim.animate(closed: light.switches.closed.contains(id), mode: light.switches.lightModes[id] ?? 0,
                         sky: sky, time: time, brightness: light.switches.decorativeLevel)
        }
        guard !editing else { return }
        let primary = activeCat.flatMap { cats[$0] == nil ? nil : $0 } ?? layout.items.first { $0.kind == .cat }?.id
        for (id, cat) in cats {
            cat.animate(light, sky: sky, time: time, gaze: id == primary ? attention : nil,
                        active: id == primary, highlighted: hovered == id, roaming: roaming)
        }
        updateNudge(primary.flatMap { cats[$0] })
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
            cats[id]?.invalidatePlacement()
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

extension RoomScene {
    /// Enter Edit at the saved placement so drag handles, support transforms
    /// and the selection outline all agree, even during an interrupted jump.
    func setEditing(_ value: Bool) {
        guard editing != value else { return }
        editing = value
        hover(nil)
        cancelNudge()
        if value, let light = relighting?.light {
            for cat in cats.values { cat.reset(light) }
        }
    }

    func chooseCat(_ id: UUID) {
        guard cats[id] != nil, id != activeCat else { return }
        if let light = relighting?.light {
            for (other, cat) in cats where other != id { cat.reset(light) }
        }
        activeCat = id
        cancelNudge()
    }

    var viewBoxes: [HitBox] {
        let saved = layout.hitBoxes
        guard !cats.isEmpty else { return saved }
        var result = saved.filter { box in
            guard let id = UUID(uuidString: box.name) else { return false }
            return cats[id] == nil
        }
        for (id, cat) in cats {
            let box = cat.hitBox
            result.append(HitBox(name: id.uuidString, min: box.center - box.half, max: box.center + box.half))
        }
        return result
    }

    func hover(_ id: UUID?, window: RoomSwitches.WindowControl? = nil) {
        for (key, trim) in dressings { trim.hovered = key == id && !editing ? window : nil }
        attention = nil
        if let id, let trim = dressings[id], hovered == id {
            if trim.hovered == nil { hovered = nil }
            return
        }
        guard hovered != id else { return }
        hovered = nil
        highlight?.removeFromParent()
        highlight = nil
        guard !editing, let id, let item = layout.item(id) else { return }
        if window != nil && dressings[id] != nil { hovered = id; return }
        guard let model = objects[id] else { return }
        if item.kind == .cat { hovered = id; return }
        guard [.deskLamp, .bedsideLamp, .monitor, .turntable].contains(item.kind),
              let component = model.components[ModelComponent.self] else { return }
        hovered = id
        // Follow the silhouette and let the depth buffer occlude hidden parts.
        var wash = UnlitMaterial(color: .init(srgbRed: 1, green: 0.94, blue: 0.76, alpha: 1))
        wash.blending = .transparent(opacity: .init(floatLiteral: 0.22))
        let layer = ModelEntity(mesh: component.mesh, materials: [wash])
        layer.scale = [1.035, 1.035, 1.055]
        layer.position.y = -0.01
        model.addChild(layer)
        highlight = layer
    }

    private func cancelNudge() {
        if let nudge { nudge.model.position = nudge.origin }
        nudge = nil
    }

    /// The playing paw can rock a nearby loose prop, never a stack or a
    /// document transform. Restore the exact origin when play is interrupted.
    private func updateNudge(_ cat: RoomCat?) {
        guard let cat, cat.brain.frame.action == .playing else { cancelNudge(); return }
        let forward = simd_quatf(angle: cat.brain.yaw, axis: [0, 1, 0]).act(SIMD3<Float>(0, 0, 1))
        if nudge == nil, cat.brain.frame.progress < 0.1 {
            let reach = cat.root.position + forward * (0.44 * cat.brain.scale)
            for item in layout.items where [.mouse, .mug, .books].contains(item.kind) {
                guard let object = objects[item.id], simd_distance(object.position, reach) < 0.23,
                      layout.subtree(item.id).count == 1 else { continue }
                nudge = (object, object.position)
                break
            }
        }
        if let nudge {
            let t = cat.brain.frame.progress
            nudge.model.position = nudge.origin + forward * (0.032 * sin(t * .pi) * abs(sin(4 * .pi * t)))
        }
    }
}
