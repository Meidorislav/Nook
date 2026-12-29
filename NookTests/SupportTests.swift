import Foundation
import Metal
import RealityKit
import Testing
@testable import Nook

struct SupportTests {
    private let room = RoomLayout.starter

    private func find(_ kind: ItemKind) throws -> RoomItem {
        try #require(room.items.first { $0.kind == kind })
    }

    @Test func legacyLayoutKeepsPlacementAndOriginalBytes() throws {
        let directory = URL.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let roots = room.items.filter { $0.parentID == nil && $0.kind != .poster }
        var document = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(room)) as? [String: Any])
        document["version"] = 1
        document["items"] = try JSONSerialization.jsonObject(with: JSONEncoder().encode(roots))
        let input = try JSONSerialization.data(withJSONObject: document)
        let primary = directory.appendingPathComponent("room.json")
        try input.write(to: primary)
        let store = LayoutStore(directory: directory)
        let result = try store.load()
        #expect(result.version == 2)
        for root in roots { #expect(result.item(root.id) == root) }
        #expect(result.items.contains { $0.kind == .poster })
        #expect(result.items.contains { $0.kind == .keyboard && $0.parentID != nil })
        #expect(try Data(contentsOf: primary) == input)
        let updated = try result.adding(.headphones)
        try store.save(updated)
        #expect(try store.load() == updated)
        #expect(try Data(contentsOf: directory.appendingPathComponent("room.backup.json")) == input)
    }

    @Test func flippingABedMovesAllOfItsBedding() throws {
        var bed = try find(.bed)
        let pillow = try find(.pillow)
        let cover = try find(.duvet)
        let start = room.transform(pillow).position
        bed.turns = 3
        let changed = room.replacing(bed)
        try changed.validate()
        let end = changed.transform(pillow).position
        #expect(abs(start.x + end.x - 2 * bed.x) < 0.0001)
        #expect(start.y == end.y)
        #expect(changed.transform(cover).position.x < bed.x)
        #expect(changed.subtree(bed.id).count == 4)
    }

    @Test func rejectsMissingParentsCyclesAndOversizedProps() throws {
        var book = RoomItem(kind: .books)
        let above = RoomItem(kind: .books, parentID: book.id)
        try RoomLayout(items: [book, above]).validate()
        book.parentID = above.id
        #expect(throws: LayoutError.support) { try RoomLayout(items: [book, above]).validate() }
        #expect(throws: LayoutError.support) { try RoomLayout(items: [above]).validate() }
        var keyboard = try find(.keyboard)
        keyboard.parentID = try find(.chair).id
        #expect(throws: LayoutError.support) { try room.replacing(keyboard).validate() }
        keyboard.parentID = try find(.nightstand).id
        #expect(throws: LayoutError.outsideSupport) { try room.replacing(keyboard).validate() }
        #expect(throws: LayoutError.noSpace) { try room.transferring(try find(.monitor), to: find(.nightstand)) }
    }

    @Test func posterAndWindowsMoveIndependently() throws {
        var poster = try find(.poster)
        let window = try find(.window)
        poster.wall = .left
        poster.offset = window.offset
        #expect(throws: LayoutError.mountedOverlap) { try room.replacing(poster).validate() }
        poster.offset = -1.4
        try room.replacing(poster).validate()
        var windowless = room
        windowless.items.removeAll { $0.kind == .window }
        #expect(windowless.item(poster.id)?.wall == .right)
        #expect(Daylight(windowless).windows.isEmpty)
    }

    @MainActor @Test func independentPropsAndNestedUndoSurviveReload() throws {
        let directory = URL.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = LayoutStore(directory: directory)
        let editor = Controls(store: store)
        editor.toggleEditing()
        let mat = try find(.deskMat), keyboard = try find(.keyboard), mug = try find(.mug)
        editor.select(mug.id)
        editor.transfer(to: nil)
        #expect(editor.selected?.parentID == nil)
        let previous = editor.layout
        editor.select(mat.id)
        editor.remove()
        #expect(editor.layout.item(keyboard.id) == nil)
        #expect(editor.layout.item(mug.id) != nil)
        editor.undo()
        #expect(editor.layout == previous)
        editor.select(try find(.desk).id)
        editor.remove()
        #expect(!editor.layout.items.contains { $0.kind == .tower || $0.kind == .deskLamp })
        #expect(editor.layout.item(mug.id) != nil)
        editor.undo()
        #expect(try store.load() == previous)
        editor.redo()
        #expect(Controls(store: store).layout == editor.layout)
    }

    @MainActor @Test(.enabled(if: MTLCreateSystemDefaultDevice() != nil))
    func movingDeskPreviewsTheWholeTreeAndMovesLight() throws {
        let scene = RoomScene()
        try scene.display(room, orbit: .room)
        var desk = try find(.desk)
        let mouse = try find(.mouse)
        let model = try #require(scene.root.findEntity(named: mouse.kind.title))
        let origin = model.position
        desk.z += 0.21
        let preview = room.replacing(desk)
        try preview.validate()
        scene.preview(desk)
        #expect(model.position == preview.transform(mouse).position)
        #expect(abs(model.position.z - origin.z - 0.21) < 0.0001)
        scene.preview(try find(.desk))
        #expect(model.position == origin)
        #expect(Daylight(preview).lamps != Daylight(room).lamps)
        var unlit = room
        unlit.items.removeAll { $0.kind == .deskLamp || $0.kind == .bedsideLamp }
        #expect(Daylight(unlit).lamps.isEmpty)
    }
}
