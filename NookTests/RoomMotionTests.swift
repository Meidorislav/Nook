import Metal
import RealityKit
import Testing
@testable import Nook

@MainActor
@Suite(.enabled(if: MTLCreateSystemDefaultDevice() != nil))
struct RoomMotionTests {
    @Test func movingPartsShareTheLitAtlasAndStayOnTheirOwner() throws {
        let layout = RoomLayout.starter
        let light = Daylight(layout)
        let root = Entity()
        var objects: [UUID: Entity] = [:]
        for (index, item) in layout.items.enumerated() where [.tower, .plant, .monitor, .mug].contains(item.kind) {
            let surface = SurfaceLight(light: light, pose: layout.pose(of: item), kind: item.kind, receiver: index)
            let mesh = try Study.geometry(item.kind, daylight: 1)
            let model = try mesh.model(name: item.kind.title, children: [], lighting: surface)
            let pose = layout.transform(item)
            model.position = pose.position
            model.orientation = simd_quatf(angle: pose.angle, axis: [0, 1, 0])
            model.scale = .init(repeating: item.kind.scale)
            root.addChild(model)
            objects[item.id] = model
        }
        let motion = try RoomMotion(layout: layout, objects: objects, root: root, light: light)
        func texture(_ item: Entity) throws -> TextureResource {
            let material = try #require(item.components[ModelComponent.self]?.materials.first as? UnlitMaterial)
            return try #require(material.color.texture?.resource)
        }
        let plant = try #require(root.findEntity(named: ItemKind.plant.title))
        let leaves = try #require(plant.findEntity(named: "Leaves"))
        let tower = try #require(root.findEntity(named: ItemKind.tower.title))
        let rotor = try #require(tower.findEntity(named: "Fan blades"))
        let ring = try #require(tower.findEntity(named: "Fan light"))
        #expect(tower.children.filter { $0.name == "Fan blades" }.count == 2)
        #expect(try texture(plant) == texture(leaves))
        #expect(try texture(tower) == texture(rotor))
        #expect(try texture(tower) == texture(ring))

        let mug = try #require(root.findEntity(named: ItemKind.mug.title))
        let steam = try #require(mug.findEntity(named: "Steam"))
        let monitor = try #require(root.findEntity(named: ItemKind.monitor.title))
        let caret = try #require(monitor.findEntity(named: "Caret"))
        let badge = try #require(monitor.findEntity(named: "Heart"))
        let rotorStart = rotor.orientation.vector
        let intensity = ring.components[OpacityComponent.self]?.opacity
        let plantStart = plant.position
        let steamStart = steam.position
        let caretStart = caret.position
        #expect(!badge.isEnabled)
        let sky = Atmosphere(wind: 0.8, event: .monitor, eventProgress: 0.5)
        motion.animate(sky, time: 1.25)
        #expect(rotor.orientation.vector != rotorStart)
        #expect(ring.components[OpacityComponent.self]?.opacity != intensity)
        #expect(plant.position == plantStart)
        #expect(abs(leaves.orientation.angle) > 0.02)
        #expect(steam.position != steamStart)
        #expect(caret.position != caretStart)
        #expect(badge.isEnabled)
        let oldPosition = steam.position(relativeTo: nil)
        mug.position.x += 0.43
        let changed = steam.position
        motion.animate(sky, time: 1.25)
        #expect(steam.position == changed)
        #expect(abs(steam.position(relativeTo: nil).x - oldPosition.x - 0.43) < 0.0001)
        motion.animate(.preset(.morning), time: 0)
        #expect(steam.position == steamStart)
        #expect(rotor.orientation.vector == rotorStart)
        #expect(!badge.isEnabled)
    }

    @Test func dustNeedsAnOpeningAndReturnsWithDirectSun() throws {
        let root = Entity()
        let closed = RoomLayout(items: [])
        let dark = try RoomMotion(layout: closed, objects: [:], root: root, light: Daylight(closed))
        dark.animate(.preset(.morning), time: 1)
        #expect(root.children.isEmpty)

        let layout = RoomLayout(items: [RoomItem(kind: .window, wall: .right, offset: -0.5)])
        let night = Daylight(layout, preset: .rainyNight)
        let motion = try RoomMotion(layout: layout, objects: [:], root: root, light: night)
        let dust = try #require(root.findEntity(named: "Sunlit dust"))
        #expect(dust.children.isEmpty)
        let morning = Daylight(layout)
        motion.relight(morning)
        motion.animate(.preset(.morning), time: 1)
        let mote = try #require(dust.children.first)
        let position = mote.position
        #expect(dust.isEnabled)
        motion.animate(.preset(.morning), time: 2)
        #expect(mote.position != position)
        motion.animate(.preset(.rainyNight), time: 3)
        #expect(!dust.isEnabled)
        motion.relight(night)
        #expect(dust.children.isEmpty)
    }
}
