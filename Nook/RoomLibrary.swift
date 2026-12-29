import SwiftUI

/// The first entry always points to the original room.json. Each copy owns a
/// separate LayoutStore, including its backup. Names never become path components.
@MainActor
final class RoomLibrary: ObservableObject {
    struct Entry: Identifiable, Codable, Equatable {
        let id: UUID
        var name: String
        var archived = false
    }

    enum Failure: LocalizedError {
        case unsaved, invalidName, duplicateName, unreadableIndex, changedIndex, unavailable, protectedRoom

        var errorDescription: String? {
            switch self {
            case .unsaved: "Save your changes before switching layouts."
            case .invalidName: "Use a name with 1 to 32 characters on one line."
            case .duplicateName: "That name is already in use. Check Trash too."
            case .unreadableIndex: "Cannot read the layout list. Saved layouts have been preserved."
            case .changedIndex: "The layout list changed on disk. Reopen Nook to reload it."
            case .unavailable: "The files for this layout are unavailable."
            case .protectedRoom: "Only an inactive copy can be moved to Trash."
            }
        }
    }

    private struct Index: Codable {
        let version: Int
        let rooms: [Entry]
    }

    private static let original = Entry(
        id: UUID(uuidString: "00000000-0000-0000-0000-000000000000")!,
        name: "My room"
    )
    private let root: LayoutStore
    private let preferences: UserDefaults
    private var selectionKey: String { "Nook.activeLayout." + root.directory.standardizedFileURL.path }
    private var folder: URL { root.directory.appendingPathComponent("Layouts", isDirectory: true) }
    private var indexURL: URL { folder.appendingPathComponent("index.json") }
    @Published private(set) var rooms = [original]
    @Published private(set) var selectedID = original.id
    private(set) var warning: String?

    var current: LayoutStore { store(for: selectedID) }
    var name: String { rooms.first { $0.id == selectedID }?.name ?? Self.original.name }

    init(store: LayoutStore, preferences: UserDefaults = .standard) {
        root = store
        self.preferences = preferences
        do {
            rooms = try readIndex()
            if let value = preferences.string(forKey: selectionKey),
               let id = UUID(uuidString: value), rooms.contains(where: { $0.id == id && !$0.archived }) {
                // A missing copy must never turn into an editable starter layout.
                try requireFiles(for: id)
                selectedID = id
            }
        } catch {
            warning = error.localizedDescription
        }
    }

    func canArchive(_ room: Entry) -> Bool {
        !room.archived && room.id != Self.original.id && room.id != selectedID
    }

    func select(_ id: UUID, using switchRoom: (LayoutStore) throws -> Void) throws {
        guard id != selectedID else { return }
        guard rooms.contains(where: { $0.id == id && !$0.archived }) else { throw Failure.unavailable }
        try checkIndex()
        try requireFiles(for: id)
        // The editor prepares the new scene and resets its history. A failed
        // read or render leaves the previous selection and preference intact.
        try switchRoom(store(for: id))
        if id == Self.original.id {
            preferences.removeObject(forKey: selectionKey)
        } else {
            preferences.set(id.uuidString, forKey: selectionKey)
        }
        warning = nil
        selectedID = id
    }

    @discardableResult
    func duplicate(_ layout: RoomLayout, named name: String) throws -> Entry {
        let room = Entry(id: UUID(), name: Self.trimmed(name))
        let next = rooms + [room]
        try Self.validate(next)
        try checkIndex()
        let copy = store(for: room.id)
        let files = FileManager.default
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        try files.createDirectory(at: copy.directory, withIntermediateDirectories: false)
        do {
            try copy.save(layout)
            try commit(next)
        } catch {
            // Only remove this operation's newly created, unpublished directory.
            try? files.removeItem(at: copy.directory)
            throw error
        }
        return room
    }

    func rename(_ id: UUID, to name: String) throws {
        guard let i = rooms.firstIndex(where: { $0.id == id && !$0.archived }) else { throw Failure.unavailable }
        var next = rooms
        next[i].name = Self.trimmed(name)
        try commit(next)
    }

    /// Trash is reversible and only changes the index. The primary file,
    /// backup and any recovered data stay together in their original directory.
    func setArchived(_ archived: Bool, for id: UUID) throws {
        guard let i = rooms.firstIndex(where: { $0.id == id }) else { throw Failure.unavailable }
        if archived && !canArchive(rooms[i]) { throw Failure.protectedRoom }
        var next = rooms
        next[i].archived = archived
        try commit(next)
    }

    private func store(for id: UUID) -> LayoutStore {
        if id == Self.original.id { return root }
        return LayoutStore(directory: folder.appendingPathComponent(id.uuidString, isDirectory: true))
    }

    private func requireFiles(for id: UUID) throws {
        guard id != Self.original.id else { return }
        let directory = store(for: id).directory
        let files = try FileManager.default.contentsOfDirectory(atPath: directory.path)
        guard files.contains("room.json") || files.contains("room.backup.json") else { throw Failure.unavailable }
    }

    private static func trimmed(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func validate(_ entries: [Entry]) throws {
        guard entries.first?.id == original.id, entries.first?.archived == false,
              Set(entries.map(\.id)).count == entries.count else { throw Failure.unreadableIndex }
        var names = Set<String>()
        for room in entries {
            guard !room.name.isEmpty, room.name.count <= 32, trimmed(room.name) == room.name,
                  room.name.rangeOfCharacter(from: .controlCharacters.union(.newlines)) == nil
            else { throw Failure.invalidName }
            guard names.insert(room.name.lowercased()).inserted else { throw Failure.duplicateName }
        }
    }

    private func readIndex() throws -> [Entry] {
        let data: Data
        do {
            data = try Data(contentsOf: indexURL)
        } catch CocoaError.fileReadNoSuchFile {
            return [Self.original]
        }
        guard let index = try? JSONDecoder().decode(Index.self, from: data), index.version == 1
        else { throw Failure.unreadableIndex }
        try Self.validate(index.rooms)
        return index.rooms
    }

    private func checkIndex() throws {
        guard try readIndex() == rooms else { throw Failure.changedIndex }
    }

    private func commit(_ next: [Entry]) throws {
        try Self.validate(next)
        try checkIndex()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let data = try JSONEncoder().encode(Index(version: 1, rooms: next))
        try data.write(to: indexURL, options: .atomic)
        rooms = next
    }
}
