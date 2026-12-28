import CoreGraphics
import Metal
import RealityKit
import Testing
@testable import Nook

struct StudyTests {
    /// Sample visible objects in the captured 2x panel, excluding its 40 pt footer.
    @MainActor @Test func picksVisibleObjectsInTheDefaultView() {
        let view = CGSize(width: 960, height: 880)
        let samples: [(String?, CGFloat, CGFloat)] = [
            ("Lamp", 178, 257), ("Monitor", 330, 242), ("Keyboard", 370, 360),
            ("Mouse", 442, 335), ("Mug", 279, 402), ("Desk", 475, 295),
            ("PC", 528, 454), ("Chair", 447, 492), ("Plant", 620, 386),
            ("Floor", 648, 545), (nil, 860, 110)
        ]
        for (name, x, y) in samples {
            let item = OrbitCamera.study.pick(point: CGPoint(x: x, y: y), viewport: view, boxes: Study.boxes)
            #expect(item == name, "Viewport point (\(x), \(y))")
        }
    }

    @MainActor @Test(.enabled(if: MTLCreateSystemDefaultDevice() != nil))
    func studyBuildsAtTheExpectedScale() throws {
        let study = try Study.make()
        let model = try #require(study.components[ModelComponent.self])
        #expect(model.materials.count == 1)
        let bounds = study.visualBounds(relativeTo: nil)
        #expect(abs(bounds.extents.x - 2.04) < 0.001)
        #expect(abs(bounds.extents.z - 2.44) < 0.001)
        #expect(abs(bounds.min.y + 0.15) < 0.001)
        #expect(abs(bounds.max.y - 1.43) < 0.001)
    }
}
