import SwiftUI

@MainActor
final class Controls: ObservableObject {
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
    private let store: LayoutStore
    let readOnly: Bool

    init(store: LayoutStore = LayoutStore()) {
        self.store = store
        do {
            history = LayoutHistory(try store.load())
            readOnly = false
        } catch {
            history = LayoutHistory(.starter)
            readOnly = true
            saveError = error.localizedDescription
        }
    }

    var layout: RoomLayout { history.current }
    var selected: RoomItem? { layout.items.first { $0.id == selection } }

    func toggleEditing() {
        guard !readOnly else { return }
        editing.toggle()
        select(editing ? selection : nil)
    }

    func select(_ id: UUID?) {
        feedback = nil
        selection = id
        highlight(editing ? selected : nil)
    }

    func add(_ kind: ItemKind) {
        do {
            let layout = try layout.adding(kind)
            commit(layout, selecting: layout.items.last?.id)
        } catch { feedback = error.localizedDescription }
    }

    func replacing(_ item: RoomItem) -> RoomLayout {
        RoomLayout(items: layout.items.map { $0.id == item.id ? item : $0 })
    }

    func move(_ item: RoomItem) {
        commit(replacing(item), selecting: item.id)
    }

    func rotate() {
        guard var item = selected else { return }
        if item.kind == .window {
            item.wall = item.wall == .left ? .right : .left
        } else {
            item.turns = (item.turns + 1) % 4
        }
        move(item)
    }

    func remove() {
        guard let selection else { return }
        commit(RoomLayout(items: layout.items.filter { $0.id != selection }), selecting: nil)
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

    private func commit(_ layout: RoomLayout, selecting id: UUID?) {
        var next = history
        do {
            try next.commit(layout)
            apply(next, selecting: id)
        } catch { feedback = error.localizedDescription }
    }

    private func apply(_ next: LayoutHistory, selecting id: UUID?) {
        guard editing, !readOnly else { return }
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
            try store.save(layout)
            saveError = nil
        } catch {
            saveError = "Not saved. " + error.localizedDescription
        }
    }
}
