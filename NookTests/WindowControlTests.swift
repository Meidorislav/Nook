import Foundation
import Metal
import RealityKit
import Testing
@testable import Nook

struct WindowControlTests {
    @Test func picksBothWallsAndLeavesOpenGlassAlone() {
        let camera = OrbitCamera.room
        let size = CGSize(width: 480, height: 440)
        for wall in Wall.allCases {
            let item = RoomItem(kind: .window, wall: wall, offset: 0.18, sill: 0.76,
                                curtains: true, stringLights: true)
            func hit(_ x: Float, _ y: Float, closed: Bool = false) -> RoomSwitches.WindowControl? {
                let p = item.position + (wall == .left ? [0.08, y, -x] : [x, y, 0.08])
                return camera.windowControl(item, at: camera.project(p, viewport: size), viewport: size,
                                            closed: closed)
            }
            #expect(hit(-1.1, 0) == .curtains)
            #expect(hit(1.1, 0) == .curtains)
            #expect(hit(0, 0) == nil)
            #expect(hit(0, 0, closed: true) == .curtains)
            #expect(hit(1.1, 0.60, closed: true) == .lights)
            #expect(hit(0, 0.8) == nil)
        }
    }

    @Test func aCoveredOpeningKeepsItsFrameButNoLightOrRainResponse() throws {
        let left = RoomItem(kind: .window, curtains: true)
        let right = RoomItem(kind: .window, wall: .right, curtains: true)
        let cat = RoomItem(kind: .cat)
        let layout = RoomLayout(items: [left, right, cat])
        try layout.validate()
        var switches = RoomSwitches()
        switches.activate(left, window: .curtains)
        let partial = Daylight(layout, switches: switches)
        #expect(partial.openings == [right] && partial.strength > 0)
        switches.activate(right, window: .curtains)
        let dark = Daylight(layout, switches: switches)
        #expect(dark.windows.count == 2 && dark.openings.isEmpty)
        #expect(dark.strength == 0)
        var brain = CatBrain(navigation: CatNavigation(layout: layout, cat: cat), seed: 1)
        brain.closedWindows = dark.closedWindows
        for _ in 0..<120 { brain.tick(1.0 / 30, sky: Atmosphere(weather: .rain)) }
        #expect(brain.frame.action == .sleeping)
        brain.closedWindows = partial.closedWindows
        brain.tick(0.05, sky: Atmosphere())
        for _ in 0..<250 where brain.frame.action != .lookingOutside {
            brain.tick(0.05, sky: Atmosphere(weather: .rain))
        }
        #expect(brain.spot.support == right.id)
        #expect(brain.frame.action == .lookingOutside)
        brain.closedWindows = dark.closedWindows
        brain.tick(0.05, sky: Atmosphere(weather: .rain))
        #expect(brain.frame.action == .sitting)
    }

    @MainActor @Test(.enabled(if: MTLCreateSystemDefaultDevice() != nil))
    func dressingsTravelWithTheWindowAndRespectUndo() throws {
        let directory = URL.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = LayoutStore(directory: directory)
        var window = RoomItem(kind: .window)
        try store.save(RoomLayout(items: [window]))
        let controls = Controls(store: store)
        let room = RoomScene()
        controls.refresh = { [unowned controls] layout in
            try room.display(layout, orbit: .room, switches: controls.switches)
        }
        controls.toggleEditing()
        window.curtains = true
        window.stringLights = true
        controls.move(window)
        let fabric = try #require(room.dressings[window.id])
        controls.toggleEditing()
        controls.activate(window.id, window: .lights)
        controls.activate(window.id, window: .curtains)
        #expect(controls.switches.lightModes[window.id] == 1)
        #expect(room.hasDaylight == false)
        controls.toggleEditing()
        controls.select(window.id)
        controls.rotate()
        let moved = try #require(try store.load().item(window.id))
        #expect(moved.wall == .right && moved.curtains == true && moved.stringLights == true)
        #expect(fabric === room.dressings[window.id])
        #expect(fabric.root.position == moved.position)
        controls.remove()
        #expect(room.dressings.isEmpty)
        controls.undo()
        #expect(room.dressings.count == 1 && !room.hasDaylight)
        controls.undo()
        controls.undo()
        #expect(room.dressings.isEmpty && room.hasDaylight)
    }
}
