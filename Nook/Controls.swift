import SwiftUI

@MainActor
final class Controls: ObservableObject {
    enum Dialog { case layouts, removeGroup, environment }
    let environment = RoomEnvironment()
    @Published var dialog: Dialog?
    @Published private(set) var lighting: LightingPreset = .morning
    @Published private(set) var switches = RoomSwitches()
    @Published var following = false
    @Published var petID: UUID?
    @Published var pinned = false
    @Published var problem: String?
    @Published var visible = false
    @Published var fps = 60
    @Published var side: CGFloat = 480
    var applySize: () -> Void = {}
    var applyRate: () -> Void = {}
    var refresh: (RoomLayout) throws -> Void = { _ in }
    var highlight: (RoomItem?) -> Void = { _ in }

    @Published private(set) var history: LayoutHistory
    @Published private(set) var editing = false
    @Published private(set) var selection: UUID?
    @Published var feedback: String?
    @Published private(set) var saveError: String?
    let library: RoomLibrary
    @Published private(set) var readOnly = false

    init(store: LayoutStore = LayoutStore()) {
        let library = RoomLibrary(store: store)
        self.library = library
        do {
            history = LayoutHistory(try library.current.load())
            readOnly = false
        } catch {
            history = LayoutHistory(.starter)
            readOnly = true
            saveError = error.localizedDescription
        }
    }

    func switchRoom(to store: LayoutStore) throws {
        guard saveError == nil || readOnly else { throw RoomLibrary.Failure.unsaved }
        let loaded = try store.load()
        let previous = switches
        switches = RoomSwitches()
        do { try refresh(loaded) }
        catch { switches = previous; throw error }
        petID = nil
        following = false
        history = LayoutHistory(loaded)
        readOnly = false
        saveError = nil
        select(nil)
    }

    var layout: RoomLayout { history.current }
    var selected: RoomItem? { layout.items.first { $0.id == selection } }

    var pet: RoomItem? {
        let pets = layout.items.filter { $0.kind == .cat }
        return pets.first { $0.id == petID } ?? pets.first
    }

    func activate(_ id: UUID?, window: RoomSwitches.WindowControl? = nil) {
        guard !editing, dialog == nil else { return }
        select(id)
        guard let item = selected else { return }
        let old = switches
        switches.activate(item, window: window)
        guard old != switches else { return }
        do { try refresh(layout) }
        catch {
            switches = old
            feedback = error.localizedDescription
        }
    }

    func inviteCat() {
        guard !readOnly, !editing, pet == nil else { return }
        do {
            let rug = layout.items.first { $0.kind == .rug }
            let added = try layout.adding(.cat, preferred: rug?.id)
            guard var item = added.items.last else { return }
            if let parent = added.item(item.parentID), parent.kind == .rug {
                var turned = item
                turned.turns = (4 - parent.turns) % 4
                if (try? added.replacing(turned).validate()) != nil { item = turned }
            }
            commit(added.replacing(item), selecting: item.id, petChange: true)
        } catch { feedback = error.localizedDescription }
    }

    func setCoat(_ coat: CatCoat) {
        guard !readOnly, !editing, var item = pet, coat != (item.coat ?? .ginger) else { return }
        item.coat = coat
        commit(replacing(item), selecting: item.id, petChange: true)
    }

    func setLighting(_ preset: LightingPreset) {
        let priorClock = environment.clock
        environment.clock.select(preset)
        let previous = lighting
        lighting = preset
        do {
            try refresh(layout)
            feedback = nil
            highlight(editing ? selected : nil)
        } catch {
            lighting = previous
            environment.clock = priorClock
            feedback = error.localizedDescription
        }
    }

    func toggleEditing() {
        guard !readOnly else { return }
        editing.toggle()
        if editing { following = false }
        select(editing ? selection : nil)
    }

    func select(_ id: UUID?) {
        feedback = nil
        selection = id
        highlight(editing ? selected : nil)
    }

    func add(_ kind: ItemKind) {
        do {
            let layout = try layout.adding(kind, preferred: selection)
            commit(layout, selecting: layout.items.last?.id)
        } catch { feedback = error.localizedDescription }
    }

    func replacing(_ item: RoomItem) -> RoomLayout {
        layout.replacing(item)
    }

    func move(_ item: RoomItem) {
        commit(replacing(item), selecting: item.id)
    }

    func rotate() {
        guard var item = selected else { return }
        if item.kind.mounted {
            do { item = try layout.mounted(item, on: item.wall == .left ? .right : .left) }
            catch { feedback = error.localizedDescription; return }
        } else if item.kind == .duvet || item.kind == .mattress {
            item.turns = (item.turns + 2) % 4
            item.z = -item.z
        } else {
            item.turns = (item.turns + 1) % 4
        }
        move(item)
    }

    func nudge(_ x: Float, _ z: Float) {
        guard dialog == nil, var item = selected else { return }
        if item.kind.mounted {
            item.offset += (item.wall == .left ? -x : x) * 0.05
            item.sill -= z * 0.05
        } else {
            let step: Float = item.parentID == nil ? 0.05 : 0.01
            item.x += x * step
            item.z += z * step
        }
        move(item)
    }

    func transfer(to parent: RoomItem?) {
        guard let item = selected else { return }
        do { move(try layout.transferring(item, to: parent)) }
        catch { feedback = error.localizedDescription }
    }

    func remove() {
        guard let selection else { return }
        let ids = layout.subtree(selection)
        commit(RoomLayout(items: layout.items.filter { !ids.contains($0.id) }), selecting: nil)
    }

    func restore() { commit(.starter, selecting: nil) }

    func undo() {
        var next = history
        next.undo()
        apply(next, selecting: nil)
    }

    func redo() {
        var next = history
        next.redo()
        apply(next, selecting: nil)
    }

    private func commit(_ layout: RoomLayout, selecting id: UUID?, petChange: Bool = false) {
        var next = history
        do {
            try next.commit(layout)
            apply(next, selecting: id, petChange: petChange)
        } catch { feedback = error.localizedDescription }
    }

    private func apply(_ next: LayoutHistory, selecting id: UUID?, petChange: Bool = false) {
        guard (editing || petChange), !readOnly else { return }
        do {
            if next.current != layout {
                try refresh(next.current)
                history = next
                save()
            }
            select(id)
        } catch { feedback = error.localizedDescription }
    }

    func save() {
        guard !readOnly else { return }
        do {
            try library.current.save(layout)
            saveError = nil
        } catch {
            saveError = "Not saved. " + error.localizedDescription
        }
    }
}
