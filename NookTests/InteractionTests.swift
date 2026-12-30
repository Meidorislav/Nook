import Foundation
import Metal
import RealityKit
import Testing
@testable import Nook

@MainActor
struct InteractionTests {
    @Test func addAndRecolorAreExplicitAndUndoable() throws {
        let directory = URL.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = LayoutStore(directory: directory)
        let rug = RoomItem(kind: .rug, turns: 1)
        let original = RoomLayout(items: [rug])
        try store.save(original)
        let controls = Controls(store: store)
        #expect(controls.pet == nil)
        controls.inviteCat()
        let cat = try #require(controls.pet)
        #expect(cat.parentID == rug.id)
        #expect(controls.layout.pose(of: cat).turns == 0)
        controls.setCoat(.tuxedo)
        #expect(try store.load().item(cat.id)?.coat == .tuxedo)
        controls.toggleEditing()
        controls.undo()
        #expect(controls.pet == cat)
        controls.undo()
        #expect(controls.layout == original)
        controls.redo()
        #expect(controls.pet == cat)
    }

    @Test func switchesStayOutOfEditHistoryAndRespectDialogs() {
        let directory = URL.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let controls = Controls(store: LayoutStore(directory: directory))
        let lamp = controls.layout.items.first { $0.kind == .deskLamp }!
        let original = controls.layout
        controls.activate(lamp.id)
        #expect(controls.switches.off == [lamp.id])
        controls.dialog = .environment
        controls.activate(lamp.id)
        #expect(controls.switches.off == [lamp.id])
        controls.dialog = nil
        controls.toggleEditing()
        controls.activate(lamp.id)
        #expect(controls.switches.off == [lamp.id])
        controls.toggleEditing()
        controls.refresh = { _ in throw LayoutError.invalidItem }
        controls.activate(lamp.id)
        #expect(controls.switches.off == [lamp.id])
        #expect(controls.feedback != nil)
        #expect(controls.layout == original && !controls.history.canUndo)
    }

    @Test(.enabled(if: MTLCreateSystemDefaultDevice() != nil))
    func visitsAreAvailableBeforeTheRendererStarts() throws {
        let directory = URL.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = LayoutStore(directory: directory)
        let cat = RoomItem(kind: .cat, x: 0.6, z: 1.1)
        let desk = RoomItem(kind: .desk, z: -1)
        let layout = RoomLayout(items: [cat, desk])
        try store.save(layout)
        let controls = Controls(store: store)
        let view = RoomView()
        view.controls = controls
        #expect(view.destinations(for: cat.id) == [.desk])
        #expect(view.destinations(for: desk.id).isEmpty)
        #expect(view.destinations(for: UUID()).isEmpty)
        try view.refresh(layout)
        #expect(view.destinations(for: cat.id) == [.desk])
    }

    @Test func zoomPreservesTheGrabbedPoint() {
        let viewport = CGSize(width: 480, height: 440)
        let p = SIMD3<Float>(0.6, 0.4, 1)
        var camera = OrbitCamera.room
        let first = camera.project(p, viewport: viewport)
        camera.zoom(to: 2.8, around: first, viewport: viewport)
        let next = camera.project(p, viewport: viewport)
        #expect(hypot(next.x - first.x, next.y - first.y) < 0.001)
    }

    @Test(.enabled(if: MTLCreateSystemDefaultDevice() != nil))
    func movingCatPicksItsLivePoseAndForgetsRemovedSupports() throws {
        let room = RoomScene()
        let cat = RoomItem(kind: .cat, x: 0.6, z: 1.1)
        let desk = RoomItem(kind: .desk, z: -1)
        let layout = RoomLayout(items: [desk, cat])
        try room.display(layout, orbit: .room)
        let pet = try #require(room.cats[cat.id])
        pet.request(.visit(.desk))
        for i in 0..<300 {
            room.animate(Atmosphere(), time: Double(i) / 30)
            if pet.brain.spot.kind == .desk { break }
        }
        #expect(pet.brain.spot.support == desk.id)
        let viewport = CGSize(width: 480, height: 440)
        let projection = OrbitCamera.room.project(pet.focus, viewport: viewport)
        let id = OrbitCamera.room.pick(point: projection, viewport: viewport, boxes: room.viewBoxes)
        #expect(id == cat.id.uuidString)
        room.hover(cat.id)
        #expect(room.hovered == cat.id)
        room.setEditing(true)
        #expect(room.hovered == nil)
        #expect(pet.root.position == cat.position)
        var moved = cat
        moved.x -= 0.2
        room.preview(moved)
        room.animate(Atmosphere(), time: 23)
        #expect(pet.root.position == moved.position)
        try room.display(RoomLayout(items: [moved]), orbit: .room)
        room.setEditing(false)
        let next = try #require(room.cats[cat.id])
        #expect(next.root.position == moved.position)
        #expect(next.brain.navigation.spots.allSatisfy { $0.support != desk.id })
        try room.display(RoomLayout(items: []), orbit: .room)
        room.hover(cat.id)
        #expect(room.cats.isEmpty && room.viewBoxes.isEmpty && room.hovered == nil)
    }

    @Test(.enabled(if: MTLCreateSystemDefaultDevice() != nil))
    func clickingInViewAndEditUsesDifferentActions() throws {
        let directory = URL.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = LayoutStore(directory: directory)
        let cat = RoomItem(kind: .cat, x: 0.8, z: 0.7)
        let deck = RoomItem(kind: .turntable, x: -0.65, z: 0.9)
        let window = RoomItem(kind: .window, wall: .right, curtains: true, stringLights: true)
        let layout = RoomLayout(items: [cat, deck, window])
        try store.save(layout)
        let controls = Controls(store: store)
        let view = RoomView()
        view.controls = controls
        try view.refresh(layout)
        func click(_ point: SIMD3<Float>, twice: Bool = false) {
            let p = OrbitCamera.room.project(point, viewport: view.bounds.size)
            view.aim(at: p)
            view.beginDrag(at: p)
            view.finishDrag(at: p, doubleClick: twice)
        }
        click(cat.position + [0, 0.2, 0], twice: true)
        #expect(controls.following && controls.petID == cat.id)
        click(deck.position + [0, 0.07, 0])
        #expect(controls.switches.playing == [deck.id])
        click(window.position + [0, 0.6, 0.08])
        click(window.position + [-1.12, 0, 0.08])
        #expect(controls.switches.lightModes[window.id] == 1)
        #expect(controls.switches.closed.contains(window.id))
        controls.toggleEditing()
        click(deck.position + [0, 0.07, 0])
        #expect(!controls.following && controls.selection == deck.id)
        #expect(controls.switches.playing == [deck.id])
        #expect(try store.load() == layout)
    }

    @Test(.enabled(if: MTLCreateSystemDefaultDevice() != nil))
    func chairBackDoesNotBlockAVisibleCatAndRecolorKeepsThePerch() throws {
        let room = RoomScene()
        let layout = RoomLayout.starter
        var item = try #require(layout.items.first { $0.kind == .cat })
        try room.display(layout, orbit: .room)
        let cat = try #require(room.cats[item.id])
        cat.request(.visit(.chair))
        for i in 0..<400 where cat.brain.spot.kind != .chair {
            room.animate(Atmosphere(), time: Double(i) / 30)
        }
        #expect(cat.brain.spot.kind == .chair)
        var camera = OrbitCamera.room
        camera.azimuth = 0.31
        let size = CGSize(width: 480, height: 440)
        let point = camera.project(cat.focus, viewport: size)
        #expect(camera.pick(point: point, viewport: size, boxes: room.viewBoxes) == item.id.uuidString)
        item.coat = .silver
        try room.display(layout.replacing(item), orbit: camera)
        #expect(room.cats[item.id]?.brain.spot == cat.brain.spot)
        #expect(room.cats[item.id]?.coat == .silver)
    }
}
