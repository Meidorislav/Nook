import CoreGraphics
import Testing
import simd
@testable import Nook

struct GeometryTests {
    private let size = CGSize(width: 480, height: 480)
    private let center = CGPoint(x: 240, y: 240)

    @Test func panelFollowsStatusItemOnSecondaryDisplay() {
        let visible = CGRect(x: -1440, y: 200, width: 1440, height: 850)
        let anchor = CGRect(x: -730, y: 1050, width: 20, height: 24)
        let panel = PanelPlacement.frame(anchor: anchor, visible: visible, size: size)
        #expect(panel.midX == anchor.midX)
        #expect(panel.maxY == anchor.minY - 6)
        #expect(panel.size == size)
    }

    @Test func panelStaysInsideVisibleFrame() {
        let visible = CGRect(x: 10, y: 32, width: 800, height: 400)
        let anchor = CGRect(x: 790, y: 432, width: 20, height: 24)
        let panel = PanelPlacement.frame(anchor: anchor, visible: visible, size: size)
        #expect(panel == CGRect(x: 324, y: 38, width: 480, height: 388))
    }

    @Test func cameraLooksAtTargetFromPositiveOctant() {
        let camera = OrbitCamera()
        let offset = camera.position - camera.target
        #expect(abs(simd_length(offset) - 8) < 0.0001)
        #expect(abs(offset.x - offset.z) < 0.0001)
        #expect(offset.x > 0 && offset.y > 0)
    }

    @Test func nearestHitWinsRegardlessOfBoxOrder() {
        let camera = OrbitCamera()
        let near = box("chair", at: (camera.position + camera.target) / 2)
        let far = box("desk", at: camera.target)
        #expect(camera.pick(point: center, viewport: size, boxes: [far, near]) == "chair")
        #expect(camera.pick(point: center, viewport: size, boxes: [near, far]) == "chair")
    }

    @Test func parallelRayMissesOffAxisAndBehindCamera() {
        let camera = OrbitCamera(azimuth: 0, elevation: 0, target: .zero)
        let boxes = [box("side", at: [1, 0, 0]), box("behind", at: [0, 0, 9])]
        #expect(camera.pick(point: center, viewport: size, boxes: boxes) == nil)
    }

    @Test func verticalScaleAndTopLeftOriginWorkAtBothDisplayScales() {
        let camera = OrbitCamera(azimuth: 0, elevation: 0, scale: 4, target: .zero)
        let boxes = [box("lamp", at: [2, 1, 0])]
        for factor: CGFloat in [1, 2] {
            let viewport = CGSize(width: 800 * factor, height: 400 * factor)
            let point = CGPoint(x: 600 * factor, y: 100 * factor)
            #expect(camera.pick(point: point, viewport: viewport, boxes: boxes) == "lamp")
        }
    }

    @Test func orbitRotatesTheRayWithTheView() {
        let camera = OrbitCamera(azimuth: .pi / 2, elevation: 0, scale: 4, target: .zero)
        let boxes = [box("monitor", at: [0, 0, -1])]
        let point = CGPoint(x: 360, y: 240)
        #expect(camera.pick(point: point, viewport: size, boxes: boxes) == "monitor")
    }

    @Test func collapsedAndOutOfBoundsViewportsCannotPick() {
        let camera = OrbitCamera()
        let boxes = [box("desk", at: camera.target)]
        #expect(camera.pick(point: .zero, viewport: .zero, boxes: boxes) == nil)
        #expect(camera.pick(point: CGPoint(x: 481, y: 240), viewport: size, boxes: boxes) == nil)
    }

    private func box(_ name: String, at point: SIMD3<Float>) -> HitBox {
        let extent = SIMD3<Float>(repeating: 0.1)
        return HitBox(name: name, min: point - extent, max: point + extent)
    }
}
