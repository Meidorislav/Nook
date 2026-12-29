import Foundation
import Metal
import RealityKit
import Testing
@testable import Nook

struct LightingTests {
    @Test func movingACasterRestoresTheWindowBeam() {
        let window = RoomItem(kind: .window)
        let sample = SIMD3<Float>(-0.1, 0, -0.8)
        let mask: [SIMD3<Float>] = [[-1.1, 0.30, -0.34], [-1.1, 1, -0.34],
                                     [-1.1, 1, 0.52], [-1.1, 0.30, 0.52]]
        for x: Float in [0, 1.4] {
            var light = Daylight(RoomLayout(items: [window]))
            light.cast(mask.map { $0 + [0, 0, x] }, indices: [0, 1, 2, 0, 2, 3], owner: 7)
            #expect(light.sunlight(at: sample) == (x == 0 ? 0 : 1))
            #expect(light.sunlight(at: sample, receiver: 7) == 1)
        }
    }

    @Test func removingTheLastWindowExtinguishesSunAndCitySpill() {
        let opening = RoomItem(kind: .window)
        let point = SIMD3<Float>(-0.1, 0, -0.8)
        let night = Daylight(RoomLayout(items: [opening]), preset: .rainyNight)
        #expect(night.sunlight(at: point) == 0)
        let closed = RoomLayout(items: [])
        let dark = Daylight(closed, preset: .rainyNight)
        for preset in LightingPreset.allCases {
            let interior = Daylight(closed, preset: preset)
            #expect(interior.sunlight(at: point) == 0)
            #expect(interior.floor(x: -1, z: 0) == dark.floor(x: -1, z: 0))
            #expect(interior.plaster(.right, horizontal: -1.3, height: 1.7)
                    == dark.plaster(.right, horizontal: -1.3, height: 1.7))
        }
        #expect(night.floor(x: -1, z: 0).z > dark.floor(x: -1, z: 0).z)
    }

    @Test func lampAndReflectedLightFollowTheirSupport() {
        var table = RoomItem(kind: .nightstand, x: -1)
        let lamp = RoomItem(kind: .bedsideLamp, parentID: table.id)
        let left = Daylight(RoomLayout(items: [table, lamp]), preset: .rainyNight)
        table.x = 1
        let right = Daylight(RoomLayout(items: [table, lamp]), preset: .rainyNight)
        let unlit = Daylight(RoomLayout(items: [table]), preset: .rainyNight)
        #expect(left.floor(x: -0.6, z: 0).x > right.floor(x: -0.6, z: 0).x)
        #expect(left.floor(x: 0.6, z: 0).x < right.floor(x: 0.6, z: 0).x)
        #expect(right.floor(x: 0.6, z: 0).x > unlit.floor(x: 0.6, z: 0).x)
    }

    @Test func aCatCanLeaveTheRugAndCannotPassThroughFurniture() throws {
        let rug = RoomItem(kind: .rug)
        let cat = RoomItem(kind: .cat, parentID: rug.id)
        let chair = RoomItem(kind: .chair, x: 1.2)
        let room = RoomLayout(items: [cat, rug, chair])
        try room.validate()
        var shifted = rug
        shifted.x = 1
        #expect(throws: LayoutError.overlap) { try room.replacing(shifted).validate() }
        var detached = try room.transferring(cat, to: nil)
        detached.z = 1.3
        try room.replacing(detached).validate()
    }

    @MainActor @Test func lightingDoesNotEditTheDocumentAndRollsBackOnFailure() {
        let directory = URL.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let controls = Controls(store: LayoutStore(directory: directory))
        controls.toggleEditing()
        let id = controls.layout.items.first?.id
        controls.select(id)
        controls.setLighting(.sunset)
        #expect(controls.lighting == .sunset)
        controls.refresh = { _ in throw LayoutError.invalidItem }
        controls.setLighting(.rainyNight)
        #expect(controls.lighting == .sunset)
        #expect(controls.feedback != nil)
        #expect(controls.selection == id)
        #expect(!controls.history.canUndo)
        #expect(!FileManager.default.fileExists(atPath: directory.path))
    }

    @MainActor @Test(.enabled(if: MTLCreateSystemDefaultDevice() != nil))
    func presetsReplaceTheSkyAndGlassWithoutChangingTheLayout() throws {
        let scene = RoomScene()
        let window = RoomItem(kind: .window)
        let right = RoomItem(kind: .window, wall: .right)
        for preset in [LightingPreset.morning, .rainyNight, .sunset] {
            try scene.display(RoomLayout(items: [window, right]), orbit: .room, preset: preset)
            #expect(scene.cities.count == 2)
            for city in scene.cities.values {
                #expect(city.preset == preset)
                #expect(city.root.children.count == (preset == .rainyNight ? 4 : 3))
            }
        }
        try scene.display(RoomLayout(items: []), orbit: .room, preset: .rainyNight)
        #expect(scene.cities.isEmpty)
    }
}
