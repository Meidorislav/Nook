import Foundation
import Testing
import simd
@testable import Nook

struct EditorTests {
    private let camera = OrbitCamera.room
    private let viewport = CGSize(width: 480, height: 440)

    private func project(_ point: SIMD3<Float>) -> CGPoint {
        let v = point - camera.target
        let back = simd_normalize(camera.position - camera.target)
        let right = simd_normalize(simd_cross(SIMD3<Float>(0, 1, 0), back))
        let up = simd_cross(back, right)
        return CGPoint(x: 240 + CGFloat(440 * simd_dot(v, right) / camera.scale),
                       y: 220 - CGFloat(440 * simd_dot(v, up) / camera.scale))
    }

    @Test func initialViewCanPickEveryItem() {
        let items = RoomLayout.starter.items
        for item in items {
            let box = item.hitBox
            let hit = camera.pick(point: project((box.min + box.max) / 2),
                                  viewport: viewport, boxes: items.map(\.hitBox))
            #expect(hit == item.id.uuidString, "Could not pick \(item.kind.title)")
        }
    }

    @Test func windowDragTransfersAndPreservesGrabHeight() {
        let window = RoomItem(kind: .window)
        let start = project(window.position + [0, 0.2, 0.12])
        let target = project([0.40, window.position.y + 0.1, -RoomLayout.halfSize])
        let moved = camera.dragged(window, from: start, to: target, viewport: viewport)
        #expect(moved.wall == .right)
        #expect(moved.offset == 0.4)
        #expect(moved.sill == 0.8)
        let along = project(window.position + [0, 0.25, -0.21])
        let shifted = camera.dragged(window, from: start, to: along, viewport: viewport)
        #expect(shifted.wall == .left)
        #expect(shifted.offset == 0.2)
        #expect(shifted.sill == 0.95)
    }

    @Test func furnitureFollowsThePointerFromAnyGrabHeight() {
        let chair = RoomItem(kind: .chair, x: -0.3, z: 0.4)
        for h: Float in [0.1, 0.5, 1.0] {
            let start = chair.position + [0.12, h, 0.06]
            let target = start + SIMD3<Float>(0.62, 0, -0.35)
            let moved = camera.dragged(chair, from: project(start), to: project(target), viewport: viewport)
            #expect(moved.id == chair.id)
            #expect(moved.x == 0.3)
            #expect(moved.z == 0.05)
        }
    }

    @MainActor @Test func editUndoRelaunchAndRestore() throws {
        let dir = URL.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = LayoutStore(directory: dir)
        let editor = Controls(store: store)
        var rendered = editor.layout
        editor.refresh = { rendered = $0 }
        editor.toggleEditing()
        editor.add(.window)
        let both = try store.load()
        #expect(rendered == both)
        #expect(editor.selected?.wall == .right)
        editor.rotate()
        #expect(editor.feedback == LayoutError.windowOverlap.errorDescription)
        #expect(rendered == both)
        editor.remove()
        editor.select(editor.layout.items.first { $0.kind == .window }?.id)
        editor.rotate()
        #expect(editor.selected?.wall == .right)
        editor.remove()
        #expect(!rendered.items.contains { $0.kind == .window })
        editor.undo()
        #expect(rendered.items.contains { $0.kind == .window && $0.wall == .right })
        editor.redo()
        editor.add(.chair)
        editor.rotate()
        #expect(editor.selected?.turns == 1)
        let reopened = Controls(store: store)
        #expect(reopened.layout == rendered)
        reopened.toggleEditing()
        reopened.restore()
        #expect(try store.load() == .starter)
        reopened.undo()
        #expect(try store.load() == rendered)
    }

    @MainActor @Test func failedRenderCannotCommitOrSave() throws {
        let dir = URL.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let editor = Controls(store: LayoutStore(directory: dir))
        editor.refresh = { _ in throw CocoaError(.coderInvalidValue) }
        editor.toggleEditing()
        editor.add(.chair)
        #expect(editor.feedback != nil)
        #expect(editor.layout == .starter)
        #expect(!editor.history.canUndo)
        #expect(!FileManager.default.fileExists(atPath: dir.path))
    }

    @Test func daylightFollowsAnOpeningAndStopsAtTheFrame() {
        let window = RoomItem(kind: .window)
        let left = Daylight(RoomLayout(items: [window]))
        let right = Daylight(RoomLayout(items: [RoomItem(kind: .window, wall: .right)]))
        let closed = Daylight(RoomLayout(items: []))
        let sun: SIMD3<Float> = [-0.1, 0, -0.8]
        #expect(left.sunlight(at: sun) == 1)
        #expect(right.sunlight(at: sun) == 0)
        #expect(right.sunlight(at: [sun.z, 0, sun.x]) == 1)
        #expect(left.sunlight(at: [-0.1, 0, -1.23]) == 0)
        #expect(left.sunlight(at: [-0.1, 0, 1.3]) == 0)
        #expect(closed.sunlight(at: sun) == 0)
        #expect(closed.strength == 0)
    }
}
