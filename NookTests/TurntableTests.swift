import Foundation
import Metal
import RealityKit
import Testing
@testable import Nook

struct TurntableTests {
    @Test func switchesAreIndependentAndDoNotInvalidateGeometry() {
        var deck = RoomItem(kind: .turntable)
        let other = RoomItem(kind: .turntable)
        var controls = RoomSwitches()
        #expect(controls.playing.isEmpty)
        controls.activate(deck)
        deck.turns = 2
        #expect(controls.playing.contains(deck.id))
        #expect(!controls.playing.contains(other.id))
        #expect(controls.variant(for: deck) == 0)
        controls.activate(deck)
        #expect(controls == RoomSwitches())
    }

    @MainActor @Test(.enabled(if: MTLCreateSystemDefaultDevice() != nil))
    func spinningCueingAndStoppingSurviveLayoutRebuilds() throws {
        let deck = RoomItem(kind: .turntable)
        let layout = RoomLayout(items: [deck])
        var controls = RoomSwitches()
        var motion: RoomMotion?
        func rebuild() throws -> Entity {
            let item = try Study.make(.turntable, daylight: 1)
            motion = try RoomMotion(layout: layout, objects: [deck.id: item], root: Entity(),
                                    light: Daylight(layout, switches: controls), previous: motion)
            return item
        }
        let stopped = try rebuild()
        let record = try #require(stopped.findEntity(named: "Record"))
        motion?.animate(Atmosphere(), time: 4)
        #expect(record.orientation.angle == 0)
        #expect(stopped.findEntity(named: "Play light")?.isEnabled == false)
        controls.activate(deck)
        let active = try rebuild()
        let arm = try #require(active.findEntity(named: "Tonearm"))
        let disc = try #require(active.findEntity(named: "Record"))
        #expect(active.findEntity(named: "Play light")?.isEnabled == true)
        for i in 0...9 { motion?.animate(Atmosphere(), time: 4 + Double(i) / 10) }
        #expect(abs(disc.orientation.angle - .pi) < 0.001)
        #expect(abs(arm.orientation.angle - 0.46) < 0.001)
        let pose = disc.orientation.vector
        motion?.animate(Atmosphere(), time: 4.9)
        #expect(disc.orientation.vector == pose)
        let moved = try rebuild()
        moved.position = [1, 0.7, -0.5]
        let inherited = try #require(moved.findEntity(named: "Record"))
        #expect(simd_distance(inherited.orientation.vector, pose) < 0.001)
        #expect(simd_distance(inherited.position(relativeTo: nil), moved.position + record.position) < 0.001)
        controls.activate(deck)
        let parked = try rebuild()
        for i in 0...10 { motion?.animate(Atmosphere(), time: 5 + Double(i) / 10) }
        let idle = try #require(parked.findEntity(named: "Record"))
        #expect(simd_distance(idle.orientation.vector, pose) < 0.001)
        #expect(parked.findEntity(named: "Tonearm")?.orientation.angle == 0)
    }
}
