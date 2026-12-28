import Metal
import RealityKit
import Testing
@testable import Nook

@MainActor
@Suite(.enabled(if: MTLCreateSystemDefaultDevice() != nil))
struct RoomSceneTests {
    @Test func movingAndRemovingWindowsReplacesOnlyLiveViews() throws {
        let scene = RoomScene()
        let left = RoomItem(kind: .window)
        let right = RoomItem(kind: .window, wall: .right, offset: -0.5, sill: 0.6)
        try scene.display(RoomLayout(items: [left, right]), orbit: .room)
        let retained = try #require(scene.cities[.left])
        try retained.setRainPreview(true)
        let other = try #require(scene.cities[.right])
        #expect(abs(other.root.position.x - right.offset) < 0.001)
        #expect(abs(other.root.position.y - right.position.y) < 0.001)
        var shifted = left
        shifted.offset = -0.45
        try scene.display(RoomLayout(items: [shifted]), orbit: .room)
        #expect(scene.cities.count == 1)
        #expect(scene.cities[.left] === retained)
        #expect(abs(retained.root.position.z - shifted.offset) < 0.001)
        #expect(retained.root.children.count == 4)
        #expect(scene.root.children.count == 1)
        try scene.display(RoomLayout(items: []), orbit: .room)
        #expect(scene.cities.isEmpty)
        #expect(scene.root.findEntity(named: "left") != nil)
        #expect(scene.root.findEntity(named: "right") != nil)
        #expect(scene.root.children.first?.children.count == 3)
    }

    @Test func dragPreviewRevertsAndFloorContactsMove() throws {
        let scene = RoomScene()
        let original = RoomItem(kind: .chair)
        let layout = RoomLayout(items: [original])
        try scene.display(layout, orbit: .room)
        var destination = original
        destination.x = 1.1
        let chair = try #require(scene.root.findEntity(named: "Chair"))
        scene.preview(destination, valid: false)
        #expect(chair.position == destination.position)
        scene.preview(original)
        #expect(chair.position == original.position)
        scene.preview(nil)
        #expect(scene.root.children.count == 1)
        let previousWall = try #require(scene.root.findEntity(named: "left"))
        let moved = RoomLayout(items: [destination])
        try scene.display(moved, orbit: .room)
        #expect(scene.root.findEntity(named: "left") === previousWall)
        #expect(scene.root.findEntity(named: "Chair")?.position == destination.position)
        #expect(Daylight(layout).floor(x: 0, z: 0).x < Daylight(moved).floor(x: 0, z: 0).x)
        #expect(Daylight(layout).floor(x: 1.1, z: 0).x > Daylight(moved).floor(x: 1.1, z: 0).x)
    }
}
