import Metal
import RealityKit
import Testing
@testable import Nook

struct WindowDressingTests {
    @MainActor @Test(.enabled(if: MTLCreateSystemDefaultDevice() != nil))
    func interruptedPullsReverseAndFrozenTimeStillAllowsManualControl() throws {
        let empty = try WindowDressing(curtains: false, lights: false)
        #expect(empty.root.children.isEmpty)
        let pair = try WindowDressing(curtains: true, lights: true)
        pair.animate(closed: true, mode: 0, sky: Atmosphere(), time: 4)
        #expect(pair.travel == 1)
        pair.animate(closed: false, mode: 0, sky: Atmosphere(), time: 4.29)
        #expect(abs(pair.travel - 0.5) < 0.001)
        pair.animate(closed: true, mode: 0, sky: Atmosphere(), time: 4.4)
        #expect(pair.travel > 0.5 && pair.travel < 1)
        pair.animate(closed: false, mode: 0, sky: Atmosphere(), time: 4.4)
        #expect(pair.travel == 0)
        pair.animate(closed: true, mode: 0, sky: Atmosphere(), time: 4.4)
        #expect(pair.travel == 1)
        #expect(pair.root.children.count == 1)
    }

    @Test func pleatsStayInsideTheFrameAndWindDoesNotMoveTheRail() {
        var art = WindowWeave()
        let sky = Atmosphere(wind: 1)
        art.draw(curtains: true, lights: false, travel: 0, mode: 0, sky: sky, time: 0)
        let initial = art.vertices
        #expect(initial.allSatisfy { abs($0.point.x) > 0.88 })
        art.draw(curtains: true, lights: false, travel: 0, mode: 0, sky: sky, time: 1)
        #expect(initial != art.vertices)
        #expect(zip(initial, art.vertices).allSatisfy { a, b in a.point.y < 0.73 || a == b })
        for i in 0...16 {
            art.draw(curtains: true, lights: false, travel: Float(i) / 16, mode: 1, sky: sky, time: Float(i))
            #expect(art.vertices.count == initial.count)
            #expect(art.vertices.allSatisfy {
                abs($0.point.x) <= 1.25 && abs($0.point.y) <= 0.74 && (0...0.09).contains($0.point.z)
            })
        }
        #expect(art.vertices.contains { abs($0.point.x) < 0.01 })
    }

    @Test func changingBulbsPreservesTheWireAndDoesNotNeedCurtains() {
        var art = WindowWeave()
        func lights(_ mode: Int, _ time: Float) -> [WindowWeave.Vertex] {
            art.draw(curtains: false, lights: true, travel: 0, mode: mode, sky: Atmosphere(), time: time)
            return art.vertices
        }
        let warm = lights(0, 0), colored = lights(1, 0), off = lights(2, 0)
        #expect(warm != colored && warm != off)
        #expect(warm == lights(0, 1))
        #expect(colored != lights(1, 1))
        #expect(warm.map(\.point) == off.map(\.point))
        #expect(warm.allSatisfy {
            abs($0.point.x) <= 1.25 && (0.48...0.74).contains($0.point.y) && (0...0.09).contains($0.point.z)
        })
    }
}
