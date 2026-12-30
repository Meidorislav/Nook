import Foundation
import Metal
import RealityKit
import Testing
@testable import Nook

struct RoomSwitchTests {
    @Test func lampsKeepTheirOwnStateAcrossMovesAndRemoval() {
        var table = RoomItem(kind: .nightstand, x: -1)
        let a = RoomItem(kind: .bedsideLamp, parentID: table.id)
        let b = RoomItem(kind: .bedsideLamp, x: 1)
        var switches = RoomSwitches()
        switches.activate(table)
        #expect(switches == RoomSwitches())
        switches.activate(a)
        #expect(switches.variant(for: a) == 1)
        #expect(switches.variant(for: b) == 0)
        table.z = 1.2
        let layout = RoomLayout(items: [table, a, b])
        let first = Daylight(layout, switches: switches)
        #expect(first.lamps == Daylight(RoomLayout(items: [b])).lamps)
        switches.activate(b)
        let dark = Daylight(layout, switches: switches)
        #expect(!first.canReuseWalls(from: dark))
        #expect(dark.lamps.isEmpty)
        #expect(dark.floor(x: 0.5, z: 0).x < first.floor(x: 0.5, z: 0).x)
        switches.activate(a)
        let restored = Daylight(RoomLayout(items: [table, a]), switches: switches)
        #expect(restored.lamps.first?.z == table.z)
        switches.activate(b)
        #expect(switches == RoomSwitches())
    }

    @Test func lampContactSurvivesWithoutLightAndNoPetShadowStaysBehind() {
        let desk = RoomItem(kind: .desk)
        let lamp = RoomItem(kind: .deskLamp, x: -0.5, parentID: desk.id)
        let cat = RoomItem(kind: .cat)
        func image(_ children: [RoomItem], off: Bool) -> [UInt8] {
            var switches = RoomSwitches()
            if off { switches.activate(lamp) }
            let layout = RoomLayout(items: [desk] + children)
            let light = Daylight(layout, switches: switches)
            let surface = SurfaceLight(light: light, pose: layout.pose(of: desk), kind: .desk, receiver: 0)
            return StudyTexture.bake(palette: [], surface: .desk, daylight: 0, children: children, lighting: surface)
        }
        let empty = image([], off: true)
        let dark = image([lamp], off: true)
        let lit = image([lamp], off: false)
        #expect(dark != empty)
        #expect(dark.reduce(0) { $0 + Int($1) } < lit.reduce(0) { $0 + Int($1) })
        #expect(image([cat], off: true) == empty)
        let withCat = Daylight(RoomLayout(items: [cat]))
        #expect(withCat.floor(x: 0, z: 0) == Daylight(RoomLayout(items: [])).floor(x: 0, z: 0))
    }

    @Test func displayColorChangesWallSpillAndSleepExtinguishesIt() {
        let monitor = RoomItem(kind: .monitor)
        let layout = RoomLayout(items: [monitor])
        let other = RoomItem(kind: .monitor)
        var switches = RoomSwitches()
        let code = Daylight(layout, switches: switches)
        switches.activate(monitor)
        #expect(switches.variant(for: monitor) == 1)
        #expect(switches.variant(for: other) == 0)
        let sunset = Daylight(layout, switches: switches)
        #expect(!sunset.canReuseWalls(from: code))
        let p = SIMD3<Float>(0, 0.4, 0.25)
        #expect(sunset.illuminate(.zero, at: p).x > code.illuminate(.zero, at: p).x)
        switches.activate(monitor)
        #expect(switches.variant(for: monitor) == 2)
        let sleep = Daylight(layout, switches: switches)
        #expect(sleep.illuminate(.zero, at: p) == Daylight(RoomLayout(items: [])).illuminate(.zero, at: p))
        switches.activate(monitor)
        #expect(switches == RoomSwitches())
    }

    @MainActor @Test(.enabled(if: MTLCreateSystemDefaultDevice() != nil))
    func screenContentsNeverOverlapAndLampsLoseEmission() throws {
        for kind in [ItemKind.deskLamp, .bedsideLamp] {
            let lit = try Study.geometry(kind, daylight: 1)
            let unlit = try Study.geometry(kind, daylight: 1, variant: 1)
            #expect(lit.vertices == unlit.vertices)
            #expect(lit.faces.contains { $0.emissive })
            #expect(!unlit.faces.contains { $0.emissive })
        }
        let monitor = RoomItem(kind: .monitor)
        let layout = RoomLayout(items: [monitor])
        var switches = RoomSwitches()
        for variant in 0...2 {
            let light = Daylight(layout, switches: switches)
            let mesh = try Study.geometry(.monitor, daylight: 1, variant: variant)
            let model = try mesh.model(name: "Display", children: [])
            let motion = try RoomMotion(layout: layout, objects: [monitor.id: model], root: Entity(), light: light)
            motion.animate(Atmosphere(event: .monitor, eventProgress: 0.5), time: 0)
            #expect((model.findEntity(named: "Caret") != nil) == (variant == 0))
            #expect((model.findEntity(named: "Heart") != nil) == (variant == 0))
            switches.activate(monitor)
        }
    }
}
